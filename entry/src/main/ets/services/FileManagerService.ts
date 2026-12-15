import {
  DeleteReport,
  FavoriteFile,
  FileFlowError,
  FileFlowErrorCode,
  FileListResult,
  FileMetadata,
  OrganizeResult,
  SortMode
} from '../core/CoreTypes';
import { toFileFlowError } from '../core/FileFlowEngine';
import { ExternalAccessService, ImportResult } from './ExternalAccessService';
import { AppServices } from './AppServices';
import { PreferencesService } from './PreferencesService';

function assertAllowed(path: string): void {
  if (AppServices.findRootForPath(path) === null) {
    throw new FileFlowError(FileFlowErrorCode.INVALID_PATH, '该位置不在允许访问的范围内');
  }
}

/**
 * File operation service. All mutations are checked against the authorized root
 * registry, executed by the platform-neutral engine, and mirrored to the
 * access-history records when a path changes.
 */
export class FileManagerService {
  static list(directory: string, sortMode: SortMode = SortMode.NAME_ASC): FileListResult {
    assertAllowed(directory);
    return AppServices.getEngine().list(directory, sortMode);
  }

  static describe(path: string): FileMetadata {
    assertAllowed(path);
    return AppServices.getEngine().describe(path);
  }

  static readText(path: string): string {
    assertAllowed(path);
    return AppServices.getEngine().readText(path);
  }

  static createFile(directory: string, name: string, content: string = ''): FileMetadata {
    assertAllowed(directory);
    return AppServices.getEngine().createFile(directory, name, content);
  }

  static createDirectory(directory: string, name: string): FileMetadata {
    assertAllowed(directory);
    return AppServices.getEngine().createDirectory(directory, name);
  }

  static rename(path: string, newName: string): FileMetadata {
    assertAllowed(path);
    const result = AppServices.getEngine().rename(path, newName);
    PreferencesService.replacePathPrefix(path, result.path);
    return result;
  }

  static copy(source: string, targetDirectory: string): FileMetadata {
    assertAllowed(source);
    assertAllowed(targetDirectory);
    return AppServices.getEngine().copy(source, targetDirectory);
  }

  static move(source: string, targetDirectory: string): FileMetadata {
    assertAllowed(source);
    assertAllowed(targetDirectory);
    const result = AppServices.getEngine().move(source, targetDirectory);
    PreferencesService.replacePathPrefix(source, result.path);
    return result;
  }

  static delete(path: string): void {
    assertAllowed(path);
    AppServices.getEngine().delete(path);
    PreferencesService.removePathPrefix(path);
  }

  static deleteMany(paths: string[]): DeleteReport {
    const allowed: string[] = [];
    const report: DeleteReport = { deleted: [], failedPaths: [], failedMessages: [] };
    for (let i = 0; i < paths.length; i++) {
      try {
        assertAllowed(paths[i]);
        allowed.push(paths[i]);
      } catch (error) {
        report.failedPaths.push(paths[i]);
        const converted = error instanceof FileFlowError ? error : toFileFlowError(error as object);
        report.failedMessages.push(converted.message);
      }
    }
    const engineReport = AppServices.getEngine().deleteMany(allowed);
    for (let i = 0; i < engineReport.deleted.length; i++) {
      report.deleted.push(engineReport.deleted[i]);
      PreferencesService.removePathPrefix(engineReport.deleted[i]);
    }
    for (let i = 0; i < engineReport.failedPaths.length; i++) {
      report.failedPaths.push(engineReport.failedPaths[i]);
      report.failedMessages.push(engineReport.failedMessages[i]);
    }
    return report;
  }

  static recordAccess(file: FileMetadata): void {
    const root = AppServices.findRootForPath(file.path);
    if (root !== null) {
      PreferencesService.addRecent(file, root.path);
    } else {
      PreferencesService.addRecent(file, '');
    }
  }

  static toggleFavorite(file: FileMetadata): boolean {
    const root = AppServices.findRootForPath(file.path);
    return PreferencesService.toggleFavorite(file, root === null ? '' : root.path);
  }

  static setFavorite(file: FileMetadata, favorite: boolean): void {
    const root = AppServices.findRootForPath(file.path);
    if (favorite) {
      PreferencesService.addFavorite(file, root === null ? '' : root.path);
    } else {
      PreferencesService.removeFavorite(file.path);
    }
  }

  static importFiles(destination: string): Promise<ImportResult> {
    assertAllowed(destination);
    return ExternalAccessService.importFiles(destination);
  }

  static organizeDirectory(directory: string): OrganizeResult {
    assertAllowed(directory);
    const result = AppServices.getEngine().organize(directory);
    for (let i = 0; i < result.moves.length; i++) {
      PreferencesService.replacePathPrefix(result.moves[i].from, result.moves[i].to);
    }
    return result;
  }

  static organizeRoot(): OrganizeResult {
    return FileManagerService.organizeDirectory(AppServices.userRoot);
  }
}
