import fs from '@ohos.file.fs';
import picker from '@ohos.file.picker';
import fileShare from '@ohos.fileshare';
import {
  FileFlowError,
  FileFlowErrorCode,
  FileMetadata,
  StorageRootInfo
} from '../core/CoreTypes';
import { toFileFlowError } from '../core/FileFlowEngine';
import {
  basename,
  cleanPath,
  joinPath,
  sanitizeEntryName
} from '../core/PathTools';
import { AppServices } from './AppServices';

export interface ImportResult {
  imported: number;
  failed: number;
  cancelled: boolean;
  message: string;
}

function decodeName(uri: string): string {
  try {
    return decodeURIComponent(basename(uri));
  } catch (error) {
    return basename(uri);
  }
}

/**
 * All user-file access outside the app sandbox goes through the system file
 * picker. Selected folders are persisted with the official fileshare API and
 * activated again on every app start. No sandbox restriction is bypassed.
 */
export class ExternalAccessService {
  static async restorePermissions(): Promise<void> {
    const roots = AppServices.getExternalRoots();
    for (let i = 0; i < roots.length; i++) {
      const policy: fileShare.PolicyInfo = {
        uri: roots[i].path,
        operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
      };
      try {
        await fileShare.activatePermission([policy]);
      } catch (error) {
        // The root stays listed; using it will surface a clear permission
        // error and the user can authorize the folder again.
      }
    }
  }

  static async authorizeFolder(): Promise<StorageRootInfo> {
    if (!canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection') ||
      !canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION,
        '当前设备不支持文件夹持久授权，请使用“导入文件”把文件复制到应用空间');
    }
    const context = AppServices.requireContext();
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    options.maxSelectNumber = 1;
    const documentPicker = new picker.DocumentViewPicker(context);
    let uris: string[] = [];
    try {
      uris = await documentPicker.select(options);
    } catch (error) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '未选择文件夹或文件选择器不可用');
    }
    if (uris.length === 0) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '未选择文件夹');
    }
    const uri = cleanPath(uris[0]);
    const policy: fileShare.PolicyInfo = {
      uri: uri,
      operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
    };
    try {
      await fileShare.persistPermission([policy]);
      await fileShare.activatePermission([policy]);
    } catch (error) {
      // Do not register a root that would silently disappear after restart.
      throw new FileFlowError(FileFlowErrorCode.PERMISSION_DENIED,
        '文件夹授权持久化失败，请重试或改用“导入文件”');
    }
    try {
      fs.listFileSync(uri);
    } catch (error) {
      throw new FileFlowError(FileFlowErrorCode.PERMISSION_DENIED, '无法访问所选文件夹，请重新授权');
    }
    const rootName = decodeName(uri);
    const root: StorageRootInfo = {
      id: 'ext_' + Date.now().toString(),
      name: rootName.length > 0 ? rootName : '已授权文件夹',
      path: uri,
      external: true
    };
    AppServices.addExternalRoot(root, true);
    return root;
  }

  static async importFiles(destination: string): Promise<ImportResult> {
    const context = AppServices.requireContext();
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FILE;
    options.maxSelectNumber = 5;
    const documentPicker = new picker.DocumentViewPicker(context);
    let uris: string[] = [];
    try {
      uris = await documentPicker.select(options);
    } catch (error) {
      return { imported: 0, failed: 0, cancelled: true, message: '' };
    }
    if (uris.length === 0) {
      return { imported: 0, failed: 0, cancelled: true, message: '' };
    }
    const result: ImportResult = { imported: 0, failed: 0, cancelled: false, message: '' };
    for (let i = 0; i < uris.length; i++) {
      try {
        ExternalAccessService.copyPickedFile(uris[i], destination);
        result.imported++;
      } catch (error) {
        result.failed++;
        if (error instanceof FileFlowError) {
          result.message = error.message;
        } else {
          result.message = toFileFlowError(error as object).message;
        }
      }
    }
    return result;
  }

  private static copyPickedFile(uri: string, destination: string): void {
    let sourceFile: fs.File | null = null;
    let destinationPath = '';
    try {
      sourceFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const rawName = sourceFile.name.length > 0 ? sourceFile.name : decodeName(uri);
      const safeName = sanitizeEntryName(rawName);
      const engine = AppServices.getEngine();
      const availableName = engine.suggestAvailableName(destination, safeName, false);
      destinationPath = joinPath(destination, availableName);
      const sourceSize = fs.statSync(sourceFile.fd).size;
      const targetFile = fs.openSync(destinationPath,
        fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      try {
        const buffer = new ArrayBuffer(64 * 1024);
        let position = 0;
        while (position < sourceSize) {
          const want = Math.min(buffer.byteLength, sourceSize - position);
          const readLength = fs.readSync(sourceFile.fd, buffer, { offset: position, length: want });
          if (readLength <= 0) {
            break;
          }
          let written = 0;
          while (written < readLength) {
            const chunk = buffer.slice(written, readLength);
            const wrote = fs.writeSync(targetFile.fd, chunk, { offset: position + written });
            if (wrote <= 0) {
              throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '写入导入文件失败');
            }
            written += wrote;
          }
          position += readLength;
        }
      } finally {
        fs.closeSync(targetFile);
      }
    } catch (error) {
      if (destinationPath.length > 0) {
        try {
          if (fs.accessSync(destinationPath)) {
            fs.unlinkSync(destinationPath);
          }
        } catch (cleanupError) {
          // Best-effort cleanup of a partially copied file.
        }
      }
      if (error instanceof FileFlowError) {
        throw error;
      }
      throw toFileFlowError(error as object);
    } finally {
      if (sourceFile !== null) {
        try {
          fs.closeSync(sourceFile);
        } catch (error) {
          // Closing errors must not hide the import result.
        }
      }
    }
  }
}
