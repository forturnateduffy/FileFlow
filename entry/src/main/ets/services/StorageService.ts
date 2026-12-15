import statvfs from '@ohos.file.statvfs';
import {
  CleanupScan,
  DeleteReport,
  FileMetadata,
  StorageAnalysis
} from '../core/CoreTypes';
import { AppServices } from './AppServices';
import { FileManagerService } from './FileManagerService';

export interface PartitionInfo {
  totalBytes: number;
  freeBytes: number;
  usedBytes: number;
  usedRatio: number;
}

export interface CleanupResult {
  deleted: number;
  failed: number;
  releasedBytes: number;
  message: string;
}

const LARGE_FILE_THRESHOLD = 5 * 1024 * 1024;
const STALE_DAYS = 30;

/**
 * Storage analysis service. Scope is explicit: the app's accessible sandbox
 * (filesDir + cacheDir). Device partition numbers are fetched separately via
 * statvfs and are never mixed into the app's own totals.
 */
export class StorageService {
  static analyzeAppSpace(): StorageAnalysis {
    return AppServices.getEngine().analyze(
      [AppServices.filesDir, AppServices.cacheDir],
      {
        maxEntries: 10000,
        maxDepth: 16,
        largeFileThreshold: LARGE_FILE_THRESHOLD,
        staleBefore: Date.now() - STALE_DAYS * 24 * 60 * 60 * 1000
      }
    );
  }

  static analyzeFilesOnly(): StorageAnalysis {
    return AppServices.getEngine().analyze(
      [AppServices.filesDir],
      {
        maxEntries: 10000,
        maxDepth: 16,
        largeFileThreshold: LARGE_FILE_THRESHOLD,
        staleBefore: Date.now() - STALE_DAYS * 24 * 60 * 60 * 1000
      }
    );
  }

  static scanCleanup(): CleanupScan {
    return AppServices.getEngine().scanCleanup(AppServices.filesDir, AppServices.cacheDir);
  }

  static getPartitionInfo(): PartitionInfo | null {
    try {
      const total = statvfs.getTotalSizeSync(AppServices.filesDir);
      const free = statvfs.getFreeSizeSync(AppServices.filesDir);
      if (total <= 0) {
        return null;
      }
      const used = Math.max(0, total - free);
      return {
        totalBytes: total,
        freeBytes: free,
        usedBytes: used,
        usedRatio: used / total
      };
    } catch (error) {
      return null;
    }
  }

  private static cleanupResult(report: DeleteReport, releasedBytes: number): CleanupResult {
    const message = report.failedPaths.length === 0
      ? '清理完成'
      : '部分文件未能清理：' + report.failedMessages[0];
    return {
      deleted: report.deleted.length,
      failed: report.failedPaths.length,
      releasedBytes: report.failedPaths.length === 0 ? releasedBytes : 0,
      message: message
    };
  }

  /**
   * Deletes cache files (never the cache directory itself). No user-authored
   * files in "我的文件" are touched by this action.
   */
  static cleanCache(): CleanupResult {
    const cleanup = StorageService.scanCleanup();
    const paths: string[] = [];
    for (let i = 0; i < cleanup.cacheFiles.length; i++) {
      paths.push(cleanup.cacheFiles[i].path);
    }
    const engineReport = AppServices.getEngine().deleteMany(paths);
    const result = StorageService.cleanupResult(engineReport, cleanup.cacheBytes);
    return result;
  }

  /**
   * Deletes recognized temporary/backup files under filesDir. The UI always
   * asks the user to confirm this operation first.
   */
  static cleanTempFiles(): CleanupResult {
    const cleanup = StorageService.scanCleanup();
    const paths: string[] = [];
    for (let i = 0; i < cleanup.tempFiles.length; i++) {
      paths.push(cleanup.tempFiles[i].path);
    }
    const report = FileManagerService.deleteMany(paths);
    return StorageService.cleanupResult(report, cleanup.tempBytes);
  }

  static totalCleanupBytes(cleanup: CleanupScan): number {
    return cleanup.cacheBytes + cleanup.tempBytes;
  }

  static cleanupFiles(cleanup: CleanupScan): FileMetadata[] {
    const files: FileMetadata[] = [];
    for (let i = 0; i < cleanup.cacheFiles.length; i++) {
      files.push(cleanup.cacheFiles[i]);
    }
    for (let i = 0; i < cleanup.tempFiles.length; i++) {
      files.push(cleanup.tempFiles[i]);
    }
    return files;
  }
}
