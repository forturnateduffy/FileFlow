import {
  AnalysisOptions,
  CATEGORY_ORDER,
  CategoryUsage,
  CleanupScan,
  DeleteReport,
  FileCategory,
  FileFlowError,
  FileFlowErrorCode,
  FileListResult,
  FileMetadata,
  FileMoveRecord,
  FileStatInfo,
  FileSystemAdapter,
  OrganizeResult,
  ScanOptions,
  ScanResult,
  SearchResult,
  SortMode,
  StorageAnalysis
} from './CoreTypes';
import {
  basename,
  categoryFolderName,
  categoryForName,
  cleanPath,
  dirname,
  isSameOrChild,
  isTempCandidate,
  joinPath,
  validateEntryName
} from './PathTools';

const DEFAULT_MAX_ENTRIES = 10000;
const DEFAULT_MAX_DEPTH = 12;
const DEFAULT_LARGE_FILE_THRESHOLD = 5 * 1024 * 1024;

function unknownErrorMessage(): string {
  return '操作失败，请稍后重试';
}

function codeOfError(error: object): string {
  if (error instanceof FileFlowError) {
    return error.code;
  }
  const candidate = error as { code?: string | number };
  if (candidate.code === undefined || candidate.code === null) {
    return '';
  }
  return candidate.code.toString();
}

/**
 * Converts both Node.js errno codes and OpenHarmony file subsystem error
 * codes into stable FileFlow error codes.
 */
export function toFileFlowError(error: object): FileFlowError {
  if (error instanceof FileFlowError) {
    return error;
  }
  const code = codeOfError(error);
  switch (code) {
    case 'ENOENT':
    case '13900002':
      return new FileFlowError(FileFlowErrorCode.NO_SUCH_FILE, '路径不存在或已被移除');
    case 'EACCES':
    case 'EPERM':
    case '13900012':
      return new FileFlowError(FileFlowErrorCode.PERMISSION_DENIED, '权限不足，无法执行该操作');
    case 'EEXIST':
    case '13900015':
      return new FileFlowError(FileFlowErrorCode.ALREADY_EXISTS, '目标名称已存在');
    case 'ENOTDIR':
    case '13900018':
      return new FileFlowError(FileFlowErrorCode.NOT_A_DIRECTORY, '目标不是文件夹');
    case 'EISDIR':
    case '13900019':
      return new FileFlowError(FileFlowErrorCode.NOT_A_FILE, '目标不是文件');
    case 'ENOSPC':
    case '13900025':
      return new FileFlowError(FileFlowErrorCode.NO_SPACE, '存储空间不足');
    case 'EROFS':
    case '13900027':
      return new FileFlowError(FileFlowErrorCode.READ_ONLY, '目标位置为只读文件系统');
    case 'EINVAL':
    case '13900020':
      return new FileFlowError(FileFlowErrorCode.INVALID_PATH, '路径或参数无效');
    case 'ENAMETOOLONG':
    case '13900030':
      return new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称或路径过长');
    case 'ELOOP':
    case '13900033':
      return new FileFlowError(FileFlowErrorCode.INVALID_PATH, '符号链接层级过多，无法访问');
    default:
      return new FileFlowError(FileFlowErrorCode.UNKNOWN, unknownErrorMessage());
  }
}

function compareText(left: string, right: string): number {
  const a = left.toLowerCase();
  const b = right.toLowerCase();
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

/**
 * Sorts folders first, then applies the requested ordering inside each group.
 */
export function sortMetadata(items: FileMetadata[], mode: SortMode): FileMetadata[] {
  const copy = items.slice();
  copy.sort((left: FileMetadata, right: FileMetadata): number => {
    if (left.isDirectory !== right.isDirectory) {
      return left.isDirectory ? -1 : 1;
    }
    let result = 0;
    if (mode === SortMode.NAME_DESC) {
      result = compareText(right.name, left.name);
    } else if (mode === SortMode.SIZE_DESC) {
      result = right.size - left.size;
    } else if (mode === SortMode.TIME_DESC) {
      result = right.mtime - left.mtime;
    } else {
      result = compareText(left.name, right.name);
    }
    if (result !== 0) {
      return result;
    }
    return compareText(left.name, right.name);
  });
  return copy;
}

function splitExtension(name: string, isDirectory: boolean): string[] {
  if (isDirectory) {
    return [name, ''];
  }
  const dot = name.lastIndexOf('.');
  if (dot <= 0 || dot === name.length - 1) {
    return [name, ''];
  }
  return [name.substring(0, dot), name.substring(dot)];
}

/**
 * The engine owns all file-operation rules. It is synchronous because the
 * sandbox UI uses synchronous OpenHarmony fs APIs for predictable small-scale
 * operations; scans are capped by entry/depth limits.
 */
export class FileFlowEngine {
  private readonly adapter: FileSystemAdapter;

  constructor(adapter: FileSystemAdapter) {
    this.adapter = adapter;
  }

  private run<T>(action: () => T): T {
    try {
      return action();
    } catch (error) {
      if (error instanceof FileFlowError) {
        throw error;
      }
      throw toFileFlowError(error as object);
    }
  }

  private assertExists(path: string): void {
    if (!this.adapter.exists(path)) {
      throw new FileFlowError(FileFlowErrorCode.NO_SUCH_FILE, '路径不存在或已被移除');
    }
  }

  private assertDirectory(path: string): FileStatInfo {
    this.assertExists(path);
    const info = this.adapter.stat(path);
    if (!info.isDirectory) {
      throw new FileFlowError(FileFlowErrorCode.NOT_A_DIRECTORY, '目标不是文件夹');
    }
    return info;
  }

  private statMetadata(path: string, rootPath?: string): FileMetadata {
    const info = this.adapter.stat(path);
    const name = basename(path);
    const result: FileMetadata = {
      path: path,
      name: name,
      isDirectory: info.isDirectory,
      size: info.isDirectory ? 0 : info.size,
      mtime: info.mtime,
      category: info.isDirectory ? FileCategory.OTHER : categoryForName(name)
    };
    if (rootPath !== undefined) {
      result.rootPath = rootPath;
    }
    return result;
  }

  /**
   * If targetDir/desiredName already exists, appends " (1)", " (2)" ... before
   * the file extension. Directory names are treated as extension-less.
   */
  suggestAvailableName(targetDir: string, desiredName: string, isDirectory: boolean): string {
    return this.run<string>((): string => {
      validateEntryName(desiredName);
      let candidate = desiredName;
      if (!this.adapter.exists(joinPath(targetDir, candidate))) {
        return candidate;
      }
      const parts = splitExtension(desiredName, isDirectory);
      for (let i = 1; i <= 9999; i++) {
        candidate = parts[0] + ' (' + i.toString() + ')' + parts[1];
        if (!this.adapter.exists(joinPath(targetDir, candidate))) {
          return candidate;
        }
      }
      throw new FileFlowError(FileFlowErrorCode.ALREADY_EXISTS, '同名文件过多，无法自动命名');
    });
  }

  list(directory: string, sortMode: SortMode = SortMode.NAME_ASC): FileListResult {
    return this.run<FileListResult>((): FileListResult => {
      this.assertDirectory(directory);
      const names = this.adapter.list(directory);
      const items: FileMetadata[] = [];
      let skipped = 0;
      for (let i = 0; i < names.length; i++) {
        const child = joinPath(directory, names[i]);
        try {
          items.push(this.statMetadata(child));
        } catch (error) {
          skipped++;
        }
      }
      const sorted = sortMetadata(items, sortMode);
      let fileCount = 0;
      let folderCount = 0;
      for (let i = 0; i < sorted.length; i++) {
        if (sorted[i].isDirectory) {
          folderCount++;
        } else {
          fileCount++;
        }
      }
      return {
        path: directory,
        items: sorted,
        fileCount: fileCount,
        folderCount: folderCount,
        skippedCount: skipped
      };
    });
  }

  /**
   * Returns metadata for a single existing file or folder.
   */
  describe(path: string): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      this.assertExists(path);
      return this.statMetadata(path);
    });
  }

  /**
   * Reads a small text file for the in-app preview. The caller is responsible
   * for checking that the file type is appropriate for text display.
   */
  readText(path: string, maxBytes: number = 200000): string {
    return this.run<string>((): string => {
      this.assertExists(path);
      const info = this.adapter.stat(path);
      if (info.isDirectory) {
        throw new FileFlowError(FileFlowErrorCode.NOT_A_FILE, '目标不是文件');
      }
      if (info.size > maxBytes) {
        throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '文件过大，暂不支持应用内预览');
      }
      return this.adapter.readText(path);
    });
  }

  createFile(directory: string, name: string, content: string = ''): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      validateEntryName(name);
      this.assertDirectory(directory);
      const target = joinPath(directory, name);
      if (this.adapter.exists(target)) {
        throw new FileFlowError(FileFlowErrorCode.ALREADY_EXISTS, '目标名称已存在');
      }
      this.adapter.writeText(target, content);
      return this.statMetadata(target);
    });
  }

  createDirectory(directory: string, name: string): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      validateEntryName(name);
      this.assertDirectory(directory);
      const target = joinPath(directory, name);
      if (this.adapter.exists(target)) {
        throw new FileFlowError(FileFlowErrorCode.ALREADY_EXISTS, '目标名称已存在');
      }
      this.adapter.makeDirectory(target);
      return this.statMetadata(target);
    });
  }

  rename(source: string, newName: string): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      validateEntryName(newName);
      this.assertExists(source);
      const sourceInfo = this.adapter.stat(source);
      const name = basename(source);
      if (name === newName) {
        return this.statMetadata(source);
      }
      const target = joinPath(dirname(source), newName);
      if (this.adapter.exists(target)) {
        throw new FileFlowError(FileFlowErrorCode.ALREADY_EXISTS, '目标名称已存在');
      }
      this.adapter.rename(source, target);
      const result = this.statMetadata(target);
      if (!sourceInfo.isDirectory) {
        result.category = categoryForName(newName);
      }
      return result;
    });
  }

  private copyRecursive(source: string, destination: string): void {
    const info = this.adapter.stat(source);
    if (info.isDirectory) {
      this.adapter.makeDirectory(destination);
      const names = this.adapter.list(source);
      for (let i = 0; i < names.length; i++) {
        this.copyRecursive(joinPath(source, names[i]), joinPath(destination, names[i]));
      }
    } else {
      this.adapter.copyFile(source, destination);
    }
  }

  /**
   * Copies a file or folder into targetDirectory. Name collisions are resolved
   * automatically with a numbered suffix, never by overwriting.
   */
  copy(source: string, targetDirectory: string): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      this.assertExists(source);
      this.assertDirectory(targetDirectory);
      const sourceInfo = this.adapter.stat(source);
      if (sourceInfo.isDirectory && isSameOrChild(source, targetDirectory)) {
        throw new FileFlowError(FileFlowErrorCode.COPY_INTO_SELF, '不能将文件夹复制到其自身内部');
      }
      const name = this.suggestAvailableName(targetDirectory, basename(source), sourceInfo.isDirectory);
      const destination = joinPath(targetDirectory, name);
      this.copyRecursive(source, destination);
      return this.statMetadata(destination);
    });
  }

  /**
   * Moves a file or folder into targetDirectory. Existing target names are
   * resolved with a numbered suffix so no data is silently overwritten.
   */
  move(source: string, targetDirectory: string): FileMetadata {
    return this.run<FileMetadata>((): FileMetadata => {
      this.assertExists(source);
      this.assertDirectory(targetDirectory);
      const sourceInfo = this.adapter.stat(source);
      if (dirname(source) === cleanPath(targetDirectory)) {
        throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '文件已在该文件夹中');
      }
      if (sourceInfo.isDirectory && isSameOrChild(source, targetDirectory)) {
        throw new FileFlowError(FileFlowErrorCode.COPY_INTO_SELF, '不能将文件夹移动到其自身内部');
      }
      const name = this.suggestAvailableName(targetDirectory, basename(source), sourceInfo.isDirectory);
      const destination = joinPath(targetDirectory, name);
      this.adapter.rename(source, destination);
      return this.statMetadata(destination);
    });
  }

  private deleteRecursive(path: string): void {
    const info = this.adapter.stat(path);
    if (info.isDirectory) {
      const names = this.adapter.list(path);
      for (let i = 0; i < names.length; i++) {
        this.deleteRecursive(joinPath(path, names[i]));
      }
      this.adapter.removeDirectory(path);
    } else {
      this.adapter.removeFile(path);
    }
  }

  delete(path: string): void {
    this.run<void>((): void => {
      this.assertExists(path);
      this.deleteRecursive(path);
    });
  }

  deleteMany(paths: string[]): DeleteReport {
    return this.run<DeleteReport>((): DeleteReport => {
      const report: DeleteReport = { deleted: [], failedPaths: [], failedMessages: [] };
      for (let i = 0; i < paths.length; i++) {
        try {
          this.assertExists(paths[i]);
          this.deleteRecursive(paths[i]);
          report.deleted.push(paths[i]);
        } catch (error) {
          const converted = error instanceof FileFlowError ? error : toFileFlowError(error as object);
          report.failedPaths.push(paths[i]);
          report.failedMessages.push(converted.message);
        }
      }
      return report;
    });
  }

  private scanRecursive(root: string, current: string, depth: number, state: ScanResult, options: ScanOptions): void {
    const maxEntries = options.maxEntries === undefined ? DEFAULT_MAX_ENTRIES : options.maxEntries;
    const maxDepth = options.maxDepth === undefined ? DEFAULT_MAX_DEPTH : options.maxDepth;
    if (state.truncated) {
      return;
    }
    if (depth > maxDepth) {
      state.truncated = true;
      return;
    }
    let names: string[] = [];
    try {
      names = this.adapter.list(current);
    } catch (error) {
      if (depth === 0) {
        state.skippedRoots.push(root);
      } else {
        state.skippedCount++;
      }
      return;
    }
    for (let i = 0; i < names.length; i++) {
      if (state.scanned >= maxEntries) {
        state.truncated = true;
        return;
      }
      const child = joinPath(current, names[i]);
      let info: FileStatInfo;
      try {
        info = this.adapter.stat(child);
      } catch (error) {
        state.skippedCount++;
        continue;
      }
      state.scanned++;
      if (info.isDirectory) {
        state.directoryCount++;
        this.scanRecursive(root, child, depth + 1, state, options);
      } else {
        state.files.push({
          path: child,
          name: names[i],
          isDirectory: false,
          size: info.size,
          mtime: info.mtime,
          category: categoryForName(names[i]),
          rootPath: root
        });
      }
      if (state.truncated) {
        return;
      }
    }
  }

  scan(roots: string[], options: ScanOptions = {}): ScanResult {
    return this.run<ScanResult>((): ScanResult => {
      const state: ScanResult = {
        roots: roots,
        files: [],
        directoryCount: 0,
        scanned: 0,
        truncated: false,
        skippedRoots: [],
        skippedCount: 0
      };
      for (let i = 0; i < roots.length; i++) {
        if (state.truncated) {
          break;
        }
        const root = roots[i];
        try {
          const info = this.adapter.stat(root);
          if (!info.isDirectory) {
            state.skippedRoots.push(root);
            continue;
          }
          this.scanRecursive(root, root, 0, state, options);
        } catch (error) {
          state.skippedRoots.push(root);
        }
      }
      return state;
    });
  }

  /**
   * Lists unsupported garbage-collection candidates in the app sandbox.
   * Cache candidates are all regular files under cacheRoot; temp candidates are
   * limited to recognized temporary/backup extensions under filesRoot.
   */
  scanCleanup(filesRoot: string, cacheRoot: string): CleanupScan {
    return this.run<CleanupScan>((): CleanupScan => {
      const result: CleanupScan = {
        cacheFiles: [],
        cacheBytes: 0,
        tempFiles: [],
        tempBytes: 0,
        truncated: false,
        skippedRoots: []
      };
      const cacheScan = this.scan([cacheRoot]);
      result.cacheFiles = cacheScan.files;
      for (let i = 0; i < cacheScan.files.length; i++) {
        result.cacheBytes += cacheScan.files[i].size;
      }
      result.truncated = cacheScan.truncated;
      result.skippedRoots = cacheScan.skippedRoots.slice();
      const filesScan = this.scan([filesRoot]);
      result.truncated = result.truncated || filesScan.truncated;
      for (let i = 0; i < filesScan.skippedRoots.length; i++) {
        result.skippedRoots.push(filesScan.skippedRoots[i]);
      }
      for (let i = 0; i < filesScan.files.length; i++) {
        const file = filesScan.files[i];
        if (isTempCandidate(file.name)) {
          result.tempFiles.push(file);
          result.tempBytes += file.size;
        }
      }
      return result;
    });
  }

  search(roots: string[], keyword: string, category: FileCategory | null, limit: number = 200): SearchResult {
    return this.run<SearchResult>((): SearchResult => {
      const normalized = keyword.trim().toLowerCase();
      const state: SearchResult = {
        keyword: keyword.trim(),
        category: category,
        items: [],
        scanned: 0,
        truncated: false,
        skippedRoots: [],
        skippedCount: 0
      };
      if (normalized.length === 0 && category === null) {
        return state;
      }
      const scanResult = this.scan(roots);
      state.scanned = scanResult.scanned;
      state.truncated = scanResult.truncated;
      state.skippedRoots = scanResult.skippedRoots.slice();
      state.skippedCount = scanResult.skippedCount;
      if (category !== null) {
        for (let i = 0; i < scanResult.files.length; i++) {
          const file = scanResult.files[i];
          if (file.category !== category) {
            continue;
          }
          if (normalized.length > 0 && file.name.toLowerCase().indexOf(normalized) < 0) {
            continue;
          }
          if (state.items.length >= limit) {
            state.truncated = true;
            break;
          }
          state.items.push(file);
        }
      } else {
        // Without a category filter, folders whose names match are useful
        // navigation results as well. Re-scan roots shallowly for directories
        // only when the keyword is present.
        for (let i = 0; i < scanResult.files.length; i++) {
          const file = scanResult.files[i];
          if (file.name.toLowerCase().indexOf(normalized) >= 0) {
            if (state.items.length >= limit) {
              state.truncated = true;
              break;
            }
            state.items.push(file);
          }
        }
        const directoryMatches = this.searchDirectories(roots, normalized, limit - state.items.length);
        state.truncated = state.truncated || directoryMatches.truncated;
        for (let i = 0; i < directoryMatches.items.length; i++) {
          state.items.push(directoryMatches.items[i]);
        }
      }
      state.items = sortMetadata(state.items, SortMode.NAME_ASC);
      return state;
    });
  }

  private searchDirectories(roots: string[], keyword: string, remaining: number): SearchResult {
    const result: SearchResult = {
      keyword: keyword,
      category: null,
      items: [],
      scanned: 0,
      truncated: false,
      skippedRoots: [],
      skippedCount: 0
    };
    if (remaining <= 0) {
      result.truncated = true;
      return result;
    }
    const stack: string[] = [];
    const depths: number[] = [];
    const stackRoots: string[] = [];
    for (let i = roots.length - 1; i >= 0; i--) {
      stack.push(roots[i]);
      depths.push(0);
      stackRoots.push(roots[i]);
    }
    while (stack.length > 0) {
      const current = stack.pop() as string;
      const depth = depths.pop() as number;
      const stackRoot = stackRoots.pop() as string;
      if (depth > DEFAULT_MAX_DEPTH) {
        result.truncated = true;
        continue;
      }
      let exists = false;
      try {
        exists = this.adapter.exists(current);
      } catch (error) {
        exists = false;
      }
      if (!exists) {
        continue;
      }
      let names: string[] = [];
      try {
        names = this.adapter.list(current);
      } catch (error) {
        if (depth === 0) {
          result.skippedRoots.push(current);
        }
        continue;
      }
      for (let i = 0; i < names.length; i++) {
        const child = joinPath(current, names[i]);
        let info: FileStatInfo;
        try {
          info = this.adapter.stat(child);
        } catch (error) {
          continue;
        }
        result.scanned++;
        if (!info.isDirectory) {
          continue;
        }
        if (names[i].toLowerCase().indexOf(keyword) >= 0) {
          if (result.items.length >= remaining) {
            result.truncated = true;
            return result;
          }
          result.items.push({
            path: child,
            name: names[i],
            isDirectory: true,
            size: 0,
            mtime: info.mtime,
            category: FileCategory.OTHER,
            rootPath: stackRoot
          });
        }
        stack.push(child);
        depths.push(depth + 1);
        stackRoots.push(stackRoot);
      }
    }
    return result;
  }

  analyze(roots: string[], options: AnalysisOptions = {}): StorageAnalysis {
    return this.run<StorageAnalysis>((): StorageAnalysis => {
      const scanResult = this.scan(roots, {
        maxEntries: options.maxEntries,
        maxDepth: options.maxDepth
      });
      const threshold = options.largeFileThreshold === undefined
        ? DEFAULT_LARGE_FILE_THRESHOLD : options.largeFileThreshold;
      const staleBefore = options.staleBefore === undefined ? 0 : options.staleBefore;
      const usages: CategoryUsage[] = [];
      for (let i = 0; i < CATEGORY_ORDER.length; i++) {
        usages.push({
          category: CATEGORY_ORDER[i],
          label: categoryFolderName(CATEGORY_ORDER[i]),
          bytes: 0,
          fileCount: 0,
          ratio: 0
        });
      }
      let totalBytes = 0;
      const largeCandidates: FileMetadata[] = [];
      const staleCandidates: FileMetadata[] = [];
      let staleBytes = 0;
      for (let i = 0; i < scanResult.files.length; i++) {
        const file = scanResult.files[i];
        totalBytes += file.size;
        for (let j = 0; j < usages.length; j++) {
          if (usages[j].category === file.category) {
            usages[j].bytes += file.size;
            usages[j].fileCount++;
            break;
          }
        }
        if (file.size >= threshold) {
          largeCandidates.push(file);
        }
        if (staleBefore > 0 && file.mtime > 0 && file.mtime < staleBefore) {
          staleCandidates.push(file);
          staleBytes += file.size;
        }
      }
      for (let i = 0; i < usages.length; i++) {
        usages[i].ratio = totalBytes > 0 ? usages[i].bytes / totalBytes : 0;
      }
      largeCandidates.sort((left: FileMetadata, right: FileMetadata): number => right.size - left.size);
      staleCandidates.sort((left: FileMetadata, right: FileMetadata): number => left.mtime - right.mtime);
      return {
        roots: roots,
        totalBytes: totalBytes,
        fileCount: scanResult.files.length,
        directoryCount: scanResult.directoryCount,
        categories: usages,
        largeFiles: largeCandidates.slice(0, 20),
        staleFiles: staleCandidates.slice(0, 50),
        staleFileCount: staleCandidates.length,
        staleBytes: staleBytes,
        largeFileThreshold: threshold,
        scanned: scanResult.scanned,
        truncated: scanResult.truncated,
        skippedRoots: scanResult.skippedRoots.slice(),
        skippedCount: scanResult.skippedCount
      };
    });
  }

  /**
   * Moves top-level files of an authorized directory into category folders:
   * 图片 / 视频 / 音频 / 文档 / 压缩包 / 其他. Directories are untouched and
   * all collisions get numbered names.
   */
  organize(root: string): OrganizeResult {
    return this.run<OrganizeResult>((): OrganizeResult => {
      this.assertDirectory(root);
      const listing = this.list(root, SortMode.NAME_ASC);
      const neededFolders: string[] = [];
      const folderNames: string[] = [];
      for (let i = 0; i < listing.items.length; i++) {
        const item = listing.items[i];
        if (item.isDirectory) {
          continue;
        }
        const folderName = categoryFolderName(item.category);
        if (folderNames.indexOf(folderName) < 0) {
          folderNames.push(folderName);
          neededFolders.push(joinPath(root, folderName));
        }
      }
      for (let i = 0; i < neededFolders.length; i++) {
        if (this.adapter.exists(neededFolders[i]) && !this.adapter.stat(neededFolders[i]).isDirectory) {
          throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION,
            '目标分类位置已存在同名文件，无法整理：' + basename(neededFolders[i]));
        }
      }
      const result: OrganizeResult = { moves: [], skippedCount: 0, createdFolders: [] };
      const movedMap: string[] = [];
      for (let i = 0; i < neededFolders.length; i++) {
        if (!this.adapter.exists(neededFolders[i])) {
          this.adapter.makeDirectory(neededFolders[i]);
          result.createdFolders.push(neededFolders[i]);
        }
      }
      for (let i = 0; i < listing.items.length; i++) {
        const item = listing.items[i];
        if (item.isDirectory) {
          result.skippedCount++;
          continue;
        }
        const folderPath = joinPath(root, categoryFolderName(item.category));
        try {
          const available = this.suggestAvailableName(folderPath, item.name, false);
          const destination = joinPath(folderPath, available);
          this.adapter.rename(item.path, destination);
          const move: FileMoveRecord = { from: item.path, to: destination };
          result.moves.push(move);
          movedMap.push(item.path);
        } catch (error) {
          if (error instanceof FileFlowError) {
            throw error;
          }
          throw toFileFlowError(error as object);
        }
      }
      return result;
    });
  }
}
