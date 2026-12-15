/**
 * FileFlow platform-neutral core types.
 *
 * These files deliberately contain no @ohos imports so that the exact same
 * logic can be compiled by the OpenHarmony toolchain and executed by Node.js
 * tests through a filesystem adapter.
 */

export enum FileCategory {
  IMAGE = 'image',
  VIDEO = 'video',
  AUDIO = 'audio',
  DOCUMENT = 'document',
  ARCHIVE = 'archive',
  OTHER = 'other'
}

export const CATEGORY_ORDER: FileCategory[] = [
  FileCategory.IMAGE,
  FileCategory.VIDEO,
  FileCategory.AUDIO,
  FileCategory.DOCUMENT,
  FileCategory.ARCHIVE,
  FileCategory.OTHER
];

export function categoryLabel(category: FileCategory): string {
  switch (category) {
    case FileCategory.IMAGE:
      return '图片';
    case FileCategory.VIDEO:
      return '视频';
    case FileCategory.AUDIO:
      return '音频';
    case FileCategory.DOCUMENT:
      return '文档';
    case FileCategory.ARCHIVE:
      return '压缩包';
    default:
      return '其他';
  }
}

export enum FileFlowErrorCode {
  INVALID_NAME = 'INVALID_NAME',
  INVALID_PATH = 'INVALID_PATH',
  NO_SUCH_FILE = 'NO_SUCH_FILE',
  PERMISSION_DENIED = 'PERMISSION_DENIED',
  ALREADY_EXISTS = 'ALREADY_EXISTS',
  NOT_A_DIRECTORY = 'NOT_A_DIRECTORY',
  NOT_A_FILE = 'NOT_A_FILE',
  COPY_INTO_SELF = 'COPY_INTO_SELF',
  INVALID_OPERATION = 'INVALID_OPERATION',
  NO_SPACE = 'NO_SPACE',
  READ_ONLY = 'READ_ONLY',
  UNKNOWN = 'UNKNOWN'
}

export class FileFlowError extends Error {
  readonly code: FileFlowErrorCode;

  constructor(code: FileFlowErrorCode, message: string) {
    super(message);
    this.name = 'FileFlowError';
    this.code = code;
  }
}

export interface FileMetadata {
  path: string;
  name: string;
  isDirectory: boolean;
  size: number;
  mtime: number;
  category: FileCategory;
  rootPath?: string;
}

export interface FileListResult {
  path: string;
  items: FileMetadata[];
  fileCount: number;
  folderCount: number;
  skippedCount: number;
}

export interface ScanOptions {
  maxEntries?: number;
  maxDepth?: number;
}

export interface ScanResult {
  roots: string[];
  files: FileMetadata[];
  directoryCount: number;
  scanned: number;
  truncated: boolean;
  skippedRoots: string[];
  skippedCount: number;
}

export interface SearchResult {
  keyword: string;
  category: FileCategory | null;
  items: FileMetadata[];
  scanned: number;
  truncated: boolean;
  skippedRoots: string[];
  skippedCount: number;
}

export interface CategoryUsage {
  category: FileCategory;
  label: string;
  bytes: number;
  fileCount: number;
  ratio: number;
}

export interface StorageAnalysis {
  roots: string[];
  totalBytes: number;
  fileCount: number;
  directoryCount: number;
  categories: CategoryUsage[];
  largeFiles: FileMetadata[];
  staleFiles: FileMetadata[];
  staleFileCount: number;
  staleBytes: number;
  largeFileThreshold: number;
  scanned: number;
  truncated: boolean;
  skippedRoots: string[];
  skippedCount: number;
}

export interface AnalysisOptions {
  maxEntries?: number;
  maxDepth?: number;
  largeFileThreshold?: number;
  staleBefore?: number;
}

export interface CleanupScan {
  cacheFiles: FileMetadata[];
  cacheBytes: number;
  tempFiles: FileMetadata[];
  tempBytes: number;
  truncated: boolean;
  skippedRoots: string[];
}

export interface DeleteReport {
  deleted: string[];
  failedPaths: string[];
  failedMessages: string[];
}

export interface FileMoveRecord {
  from: string;
  to: string;
}

export interface OrganizeResult {
  moves: FileMoveRecord[];
  skippedCount: number;
  createdFolders: string[];
}

export enum SortMode {
  NAME_ASC = 'name_asc',
  NAME_DESC = 'name_desc',
  SIZE_DESC = 'size_desc',
  TIME_DESC = 'time_desc'
}

export enum RecommendationAction {
  OPEN_SEARCH = 'open_search',
  OPEN_FILES = 'open_files',
  OPEN_ANALYSIS = 'open_analysis',
  OPEN_FAVORITES = 'open_favorites',
  ORGANIZE_ROOT = 'organize_root',
  NONE = 'none'
}

export interface RecentFile {
  path: string;
  name: string;
  category: FileCategory;
  size: number;
  openedAt: number;
  rootPath: string;
}

export interface FavoriteFile {
  path: string;
  name: string;
  category: FileCategory;
  size: number;
  addedAt: number;
  rootPath: string;
}

export interface CommonFolder {
  path: string;
  name: string;
  rootPath: string;
  visits: number;
  lastVisitedAt: number;
}

export interface AssistantContext {
  recent: RecentFile[];
  favorites: FavoriteFile[];
  commonFolders: CommonFolder[];
  analysis: StorageAnalysis | null;
  rootPath: string;
  rootFileCount: number;
  now: number;
}

export interface Recommendation {
  id: string;
  title: string;
  detail: string;
  actionLabel: string;
  actionType: RecommendationAction;
  target: string;
}

export interface FileStatInfo {
  isDirectory: boolean;
  size: number;
  mtime: number;
}

/**
 * A root that the user is allowed to browse. AppServices always adds the
 * application's own "我的文件" root; external roots only appear after the user
 * explicitly picks and authorizes a folder.
 */
export interface StorageRootInfo {
  id: string;
  name: string;
  path: string;
  external: boolean;
}

/**
 * Minimal filesystem surface used by FileFlowEngine. Application code injects
 * an @ohos.file.fs adapter; tests inject a Node.js fs adapter.
 */
export interface FileSystemAdapter {
  exists(path: string): boolean;
  stat(path: string): FileStatInfo;
  list(path: string): string[];
  readText(path: string): string;
  writeText(path: string, content: string): void;
  makeDirectory(path: string): void;
  removeFile(path: string): void;
  removeDirectory(path: string): void;
  rename(oldPath: string, newPath: string): void;
  copyFile(source: string, destination: string): void;
}
