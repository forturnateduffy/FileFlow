import fs from '@ohos.file.fs';
import {
  FileStatInfo,
  FileSystemAdapter
} from '../core/CoreTypes';
import { toFileFlowError } from '../core/FileFlowEngine';

/**
 * OpenHarmony implementation of the core filesystem adapter. All methods are
 * synchronous because file operations are short and the UI can then refresh in
 * one predictable step; long scans are entry-limited by FileFlowEngine.
 */
export class OhosFsAdapter implements FileSystemAdapter {
  exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (error) {
      return false;
    }
  }

  stat(path: string): FileStatInfo {
    try {
      const info = fs.statSync(path);
      return {
        isDirectory: info.isDirectory(),
        size: info.size,
        mtime: info.mtime * 1000
      };
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  list(path: string): string[] {
    try {
      return fs.listFileSync(path);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  readText(path: string): string {
    try {
      return fs.readTextSync(path);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  writeText(path: string, content: string): void {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(path,
        fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      fs.writeSync(file.fd, content);
    } catch (error) {
      throw toFileFlowError(error as object);
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (error) {
          // Closing errors must not hide the original operation result.
        }
      }
    }
  }

  makeDirectory(path: string): void {
    try {
      fs.mkdirSync(path);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  removeFile(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  removeDirectory(path: string): void {
    try {
      fs.rmdirSync(path);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  rename(oldPath: string, newPath: string): void {
    try {
      fs.renameSync(oldPath, newPath);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }

  copyFile(source: string, destination: string): void {
    try {
      fs.copyFileSync(source, destination);
    } catch (error) {
      throw toFileFlowError(error as object);
    }
  }
}
