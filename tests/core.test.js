'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const { NodeFsAdapter, toForwardSlashes } = require('./node-adapter');
const {
  FileCategory,
  FileFlowError,
  FileFlowErrorCode,
  RecommendationAction,
  SortMode
} = require('./build/core/CoreTypes');
const {
  categoryForName,
  formatBytes,
  formatDateTime,
  isSameOrChild,
  sanitizeEntryName,
  validateEntryName
} = require('./build/core/PathTools');
const {
  FileFlowEngine,
  sortMetadata,
  toFileFlowError
} = require('./build/core/FileFlowEngine');
const { AssistantEngine } = require('./build/core/AssistantEngine');

function expectFlowError(fn, code) {
  let thrown = null;
  try {
    fn();
  } catch (error) {
    thrown = error;
  }
  assert.ok(thrown, 'expected a FileFlowError to be thrown');
  assert.ok(thrown instanceof FileFlowError, 'thrown value should be a FileFlowError');
  assert.equal(thrown.code, code);
  return thrown;
}

function withSandbox(t, prefix) {
  const root = toForwardSlashes(fs.mkdtempSync(path.join(os.tmpdir(), prefix || 'fileflow-test-')));
  t.after(() => {
    fs.rmSync(root, { recursive: true, force: true });
  });
  return root;
}

function engineFor(root) {
  const adapter = new NodeFsAdapter();
  return { adapter, engine: new FileFlowEngine(adapter), root };
}

test('分类与格式化：按扩展名识别六大类，格式化大小与时间', () => {
  assert.equal(categoryForName('photo.JPG'), FileCategory.IMAGE);
  assert.equal(categoryForName('clip.mp4'), FileCategory.VIDEO);
  assert.equal(categoryForName('song.flac'), FileCategory.AUDIO);
  assert.equal(categoryForName('report.final.PDF'), FileCategory.DOCUMENT);
  assert.equal(categoryForName('backup.tar.gz'), FileCategory.ARCHIVE);
  assert.equal(categoryForName('unknown.bin'), FileCategory.OTHER);
  assert.equal(categoryForName('.env'), FileCategory.OTHER);
  assert.equal(formatBytes(0), '0 B');
  assert.equal(formatBytes(1024), '1.00 KB');
  assert.equal(formatBytes(5 * 1024 * 1024), '5.00 MB');
  assert.equal(formatDateTime(0), '--');
  assert.match(formatDateTime(1710000000000), /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/);
});

test('名称校验：拒绝空名、路径分隔符、穿越名称和非法字符', () => {
  assert.doesNotThrow(() => validateEntryName('年度总结 2026.md'));
  expectFlowError(() => validateEntryName(''), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('   '), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName(' 前后空格 '), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('.'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('..'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('../escape'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('a/b'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('a\\b'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('bad:name'), FileFlowErrorCode.INVALID_NAME);
  expectFlowError(() => validateEntryName('x'.repeat(129)), FileFlowErrorCode.INVALID_NAME);
});

test('路径关系：识别父子路径并拒绝伪前缀', () => {
  assert.equal(isSameOrChild('/a/b', '/a/b/c'), true);
  assert.equal(isSameOrChild('/a/b', '/a/b'), true);
  assert.equal(isSameOrChild('/a/b', '/a/bc'), false);
  assert.equal(isSameOrChild('file://docs/a', 'file://docs/a/b.txt'), true);
  assert.equal(isSameOrChild('/a/b', '/a'), false);
});

test('创建与读取：真实文件创建后可读取内容并列出元数据', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  const folder = engine.createDirectory(root, '工作区');
  assert.equal(folder.isDirectory, true);
  assert.equal(folder.name, '工作区');

  const file = engine.createFile(folder.path, '说明.txt', 'FileFlow 真实文件内容');
  assert.equal(file.isDirectory, false);
  assert.equal(file.category, FileCategory.DOCUMENT);
  assert.equal(file.name, '说明.txt');
  assert.equal(adapter.readText(file.path), 'FileFlow 真实文件内容');
  assert.ok(file.size > 0);
  assert.ok(file.mtime > 0);

  const listing = engine.list(folder.path);
  assert.equal(listing.items.length, 1);
  assert.equal(listing.fileCount, 1);
  assert.equal(listing.folderCount, 0);
  assert.equal(listing.items[0].path, file.path);
});

test('预览读取：读取小文本、拒绝超大文件与目录', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  const textFile = engine.createFile(root, 'preview.md', '# 标题\n正文');
  assert.equal(engine.describe(textFile.path).name, 'preview.md');
  assert.equal(engine.readText(textFile.path), '# 标题\n正文');
  const folder = engine.createDirectory(root, '目录');
  expectFlowError(() => engine.readText(folder.path), FileFlowErrorCode.NOT_A_FILE);
  const large = engine.createFile(root, 'large.txt', 'x'.repeat(300));
  expectFlowError(() => engine.readText(large.path, 200), FileFlowErrorCode.INVALID_OPERATION);
  expectFlowError(() => engine.describe(root + '/missing.txt'), FileFlowErrorCode.NO_SUCH_FILE);
});

test('导入名称清洗：替换非法字符、控制长度并保留扩展名', () => {
  assert.equal(sanitizeEntryName('report:final?.txt'), 'report_final_.txt');
  assert.equal(sanitizeEntryName('  spaced name  '), 'spaced name');
  assert.equal(sanitizeEntryName(''), '导入文件');
  assert.equal(sanitizeEntryName('..'), '导入文件');
  const longName = sanitizeEntryName('a'.repeat(200) + '.txt');
  assert.equal(longName.length, 128);
  assert.equal(longName.endsWith('.txt'), true);
});

test('空目录：列表为空、统计为零、整理不产生文件夹', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  const listing = engine.list(root);
  assert.deepEqual(listing.items, []);
  assert.equal(listing.fileCount, 0);
  assert.equal(listing.folderCount, 0);
  const analysis = engine.analyze([root]);
  assert.equal(analysis.totalBytes, 0);
  assert.equal(analysis.fileCount, 0);
  for (const category of analysis.categories) {
    assert.equal(category.ratio, 0);
  }
  const organized = engine.organize(root);
  assert.equal(organized.moves.length, 0);
  assert.equal(organized.createdFolders.length, 0);
  assert.deepEqual(engine.search([root], 'anything', null).items, []);
});

test('重命名：成功迁移内容；重名与非法名称被拒绝；同名重命名安全', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  const first = engine.createFile(root, '初稿.txt', 'draft');
  engine.createFile(root, '已存在.txt', 'other');
  const renamed = engine.rename(first.path, '终稿.md');
  assert.equal(renamed.name, '终稿.md');
  assert.equal(renamed.category, FileCategory.DOCUMENT);
  assert.equal(adapter.exists(first.path), false);
  assert.equal(adapter.readText(renamed.path), 'draft');

  expectFlowError(() => engine.rename(renamed.path, '已存在.txt'), FileFlowErrorCode.ALREADY_EXISTS);
  expectFlowError(() => engine.rename(renamed.path, 'bad/name.txt'), FileFlowErrorCode.INVALID_NAME);
  const same = engine.rename(renamed.path, '终稿.md');
  assert.equal(same.path, renamed.path);
});

test('复制与移动：递归复制文件夹、二进制文件保持原样、重名自动编号', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  const source = engine.createDirectory(root, '项目');
  engine.createDirectory(source.path, '子目录');
  engine.createFile(source.path, '说明.md', '# 项目说明');
  engine.createFile(path.join(source.path, '子目录').replace(/\\/g, '/'), '数据.txt', 'nested');
  const binaryPath = source.path + '/logo.bin';
  fs.writeFileSync(binaryPath, Buffer.from([0, 1, 2, 255, 128, 64]));

  const target = root + '/归档';
  engine.createDirectory(root, '归档');
  const copied = engine.copy(source.path, target);
  assert.equal(copied.name, '项目');
  assert.equal(copied.isDirectory, true);
  assert.equal(adapter.readText(copied.path + '/说明.md'), '# 项目说明');
  assert.equal(adapter.readText(copied.path + '/子目录/数据.txt'), 'nested');
  assert.deepEqual(fs.readFileSync(copied.path + '/logo.bin'), Buffer.from([0, 1, 2, 255, 128, 64]));

  const copiedAgain = engine.copy(source.path, target);
  assert.equal(copiedAgain.name, '项目 (1)');

  const moved = engine.move(copied.path + '/说明.md', target);
  assert.equal(moved.name, '说明.md');
  assert.equal(adapter.exists(copied.path + '/说明.md'), false);
  assert.equal(adapter.readText(target + '/说明.md'), '# 项目说明');

  const conflictMove = engine.copy(source.path + '/说明.md', target);
  assert.equal(conflictMove.name, '说明 (1).md');
  const movedConflict = engine.move(source.path + '/说明.md', target);
  assert.equal(movedConflict.name, '说明 (2).md');
});

test('复制与移动：禁止把文件夹复制/移动到自身内部；同一目录移动被拒绝', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  const folder = engine.createDirectory(root, '资料');
  const child = engine.createDirectory(folder.path, '子级');
  engine.createFile(child.path, 'a.txt', 'a');
  expectFlowError(() => engine.copy(folder.path, child.path), FileFlowErrorCode.COPY_INTO_SELF);
  expectFlowError(() => engine.copy(folder.path, folder.path), FileFlowErrorCode.COPY_INTO_SELF);
  expectFlowError(() => engine.move(folder.path, child.path), FileFlowErrorCode.COPY_INTO_SELF);
  const file = engine.createFile(folder.path, 'b.txt', 'b');
  expectFlowError(() => engine.move(file.path, folder.path), FileFlowErrorCode.INVALID_OPERATION);
});

test('删除：递归删除非空目录和文件；删除不存在路径报错；批量删除汇总失败', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  const folder = engine.createDirectory(root, '待删除');
  engine.createDirectory(folder.path, '子目录');
  engine.createFile(folder.path, 'a.txt', 'a');
  engine.delete(folder.path);
  assert.equal(adapter.exists(folder.path), false);
  expectFlowError(() => engine.delete(folder.path), FileFlowErrorCode.NO_SUCH_FILE);

  const report = engine.deleteMany([root + '/不存在.txt']);
  assert.equal(report.failedPaths.length, 1);
  assert.equal(report.failedMessages[0].includes('不存在'), true);
});

test('搜索与分类：关键词不区分大小写，按分类筛选，包含匹配的文件夹', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  engine.createDirectory(root, 'Report-2026');
  const docs = engine.createDirectory(root, '资料');
  engine.createFile(docs.path, 'Report.pdf', 'pdf');
  engine.createFile(docs.path, 'report.txt', 'txt');
  engine.createFile(root, 'MyReport.png', 'not-a-real-image');
  engine.createFile(root, 'Other.zip', 'zip');

  const byName = engine.search([root], 'REPORT', null);
  const names = byName.items.map(item => item.name).sort();
  assert.deepEqual(names, ['MyReport.png', 'Report-2026', 'Report.pdf', 'report.txt']);

  const images = engine.search([root], '', FileCategory.IMAGE);
  assert.deepEqual(images.items.map(item => item.name), ['MyReport.png']);

  const docsFiltered = engine.search([root], 'report', FileCategory.DOCUMENT);
  assert.deepEqual(docsFiltered.items.map(item => item.name).sort(), ['Report.pdf', 'report.txt']);
  assert.equal(engine.search([root], '', null).items.length, 0);
});

test('无效路径：不存在目录、把文件当目录、缺少父目录、没有权限的根被记录', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  const file = engine.createFile(root, 'plain.txt', 'x');
  expectFlowError(() => engine.list(root + '/missing'), FileFlowErrorCode.NO_SUCH_FILE);
  expectFlowError(() => engine.list(file.path), FileFlowErrorCode.NOT_A_DIRECTORY);
  expectFlowError(() => engine.createFile(root + '/missing', 'a.txt', 'a'), FileFlowErrorCode.NO_SUCH_FILE);
  expectFlowError(() => engine.createDirectory(root + '/missing', 'sub'), FileFlowErrorCode.NO_SUCH_FILE);
  expectFlowError(() => engine.copy(file.path, root + '/missing'), FileFlowErrorCode.NO_SUCH_FILE);
  const scan = engine.scan([file.path, root + '/missing', root]);
  assert.equal(scan.skippedRoots.length, 2);
  assert.equal(scan.files.length, 1);
  const analysis = engine.analyze([file.path, root + '/missing']);
  assert.equal(analysis.fileCount, 0);
  assert.equal(analysis.skippedRoots.length, 2);
});

test('权限不足：底层 EACCES 注入映射为 PERMISSION_DENIED，不泄露未处理异常', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  const original = adapter.writeText.bind(adapter);
  adapter.writeText = (target, content) => {
    if (target.includes('blocked.txt')) {
      const error = new Error('injected permission denied');
      error.code = 'EACCES';
      throw error;
    }
    return original(target, content);
  };
  const error = expectFlowError(
    () => engine.createFile(root, 'blocked.txt', 'x'),
    FileFlowErrorCode.PERMISSION_DENIED
  );
  assert.match(error.message, /权限不足/);
  assert.equal(toFileFlowError({ code: '13900012' }).code, FileFlowErrorCode.PERMISSION_DENIED);
  assert.equal(toFileFlowError({ code: '13900015' }).code, FileFlowErrorCode.ALREADY_EXISTS);
  assert.equal(toFileFlowError({ code: 'ENOSPC' }).code, FileFlowErrorCode.NO_SPACE);
  assert.equal(toFileFlowError(new Error('unexpected')).code, FileFlowErrorCode.UNKNOWN);
});

test('存储统计：按类型累计字节、比例、大文件与过期文件；统计仅覆盖传入根目录', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  fs.writeFileSync(root + '/photo.png', Buffer.alloc(100));
  fs.writeFileSync(root + '/video.mp4', Buffer.alloc(400));
  fs.writeFileSync(root + '/note.txt', Buffer.alloc(50));
  fs.writeFileSync(root + '/archive.zip', Buffer.alloc(200));
  fs.writeFileSync(root + '/blob.dat', Buffer.alloc(30));
  const outside = withSandbox(t, 'fileflow-outside-');
  fs.writeFileSync(outside + '/outside.bin', Buffer.alloc(999));
  const oldTime = new Date(Date.now() - 40 * 86400000);
  fs.utimesSync(root + '/note.txt', oldTime, oldTime);

  const analysis = engine.analyze([root], {
    largeFileThreshold: 300,
    staleBefore: Date.now() - 30 * 86400000
  });
  assert.equal(analysis.totalBytes, 780);
  assert.equal(analysis.fileCount, 5);
  assert.equal(analysis.directoryCount, 0);
  assert.equal(analysis.truncated, false);
  assert.equal(analysis.skippedRoots.length, 0);
  const bytes = {};
  for (const usage of analysis.categories) {
    bytes[usage.category] = usage.bytes;
  }
  assert.equal(bytes[FileCategory.IMAGE], 100);
  assert.equal(bytes[FileCategory.VIDEO], 400);
  assert.equal(bytes[FileCategory.DOCUMENT], 50);
  assert.equal(bytes[FileCategory.ARCHIVE], 200);
  assert.equal(bytes[FileCategory.OTHER], 30);
  const ratioSum = analysis.categories.reduce((sum, item) => sum + item.ratio, 0);
  assert.ok(Math.abs(ratioSum - 1) < 1e-9);
  assert.deepEqual(analysis.largeFiles.map(item => item.name), ['video.mp4']);
  assert.equal(analysis.staleFileCount, 1);
  assert.equal(analysis.staleFiles[0].name, 'note.txt');
  assert.equal(analysis.staleBytes, 50);
  assert.ok(analysis.largeFileThreshold === 300);
});

test('存储统计：空根目录、无效根与截断标记', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  for (let i = 0; i < 5; i++) {
    fs.writeFileSync(root + '/f' + i + '.txt', 'x');
  }
  const limited = engine.analyze([root], { maxEntries: 2 });
  assert.equal(limited.truncated, true);
  assert.equal(limited.fileCount <= 2, true);
  const empty = engine.analyze([root + '/empty']);
  assert.equal(empty.fileCount, 0);
  assert.equal(empty.skippedRoots.length, 1);
});

test('清理扫描：缓存文件、临时与备份文件、字节汇总', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  const filesRoot = root + '/files';
  const cacheRoot = root + '/cache';
  fs.mkdirSync(filesRoot);
  fs.mkdirSync(cacheRoot);
  fs.writeFileSync(filesRoot + '/keep.txt', 'keep');
  fs.writeFileSync(filesRoot + '/draft.tmp', '12345');
  fs.writeFileSync(filesRoot + '/old.bak', '123');
  fs.writeFileSync(cacheRoot + '/cache.bin', '1234567890');
  fs.mkdirSync(cacheRoot + '/nested');
  fs.writeFileSync(cacheRoot + '/nested/thumb.bin', '1234');

  const cleanup = engine.scanCleanup(filesRoot, cacheRoot);
  assert.equal(cleanup.cacheBytes, 14);
  assert.equal(cleanup.cacheFiles.length, 2);
  assert.equal(cleanup.tempFiles.length, 2);
  assert.equal(cleanup.tempBytes, 8);
  assert.equal(cleanup.truncated, false);

  const report = engine.deleteMany([filesRoot + '/draft.tmp', filesRoot + '/missing.tmp']);
  assert.equal(report.deleted.length, 1);
  assert.equal(report.failedPaths.length, 1);
  assert.equal(fs.existsSync(filesRoot + '/draft.tmp'), false);
  assert.equal(fs.existsSync(filesRoot + '/keep.txt'), true);
});

test('智能整理：只移动顶层文件到六类文件夹，目录保留，重名自动编号', (t) => {
  const root = withSandbox(t);
  const { adapter, engine } = engineFor(root);
  engine.createFile(root, 'a.jpg', 'img');
  engine.createFile(root, 'b.txt', 'doc');
  engine.createFile(root, 'c.zip', 'zip');
  engine.createDirectory(root, '保留目录');
  engine.createDirectory(root, '文档');
  fs.writeFileSync(root + '/文档/b.txt', 'old');

  const organized = engine.organize(root);
  assert.equal(organized.skippedCount, 2);
  assert.equal(organized.moves.length, 3);
  assert.ok(organized.createdFolders.length >= 2);
  assert.equal(adapter.readText(root + '/图片/a.jpg'), 'img');
  assert.equal(adapter.readText(root + '/文档/b (1).txt'), 'doc');
  assert.equal(adapter.readText(root + '/压缩包/c.zip'), 'zip');
  assert.equal(adapter.exists(root + '/文档/b.txt'), true);
  assert.equal(adapter.exists(root + '/保留目录'), true);

  fs.writeFileSync(root + '/x.mp4', 'video');
  fs.writeFileSync(root + '/视频', 'this is a file and blocks the folder');
  expectFlowError(() => engine.organize(root), FileFlowErrorCode.INVALID_OPERATION);
});

test('排序：文件夹优先，名称/大小/时间排序稳定', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  engine.createFile(root, 'b.txt', 'bb');
  engine.createFile(root, 'a.txt', 'a');
  engine.createDirectory(root, 'folder');
  const listing = engine.list(root, SortMode.NAME_ASC);
  assert.deepEqual(listing.items.map(item => item.name), ['folder', 'a.txt', 'b.txt']);
  const descending = engine.list(root, SortMode.NAME_DESC);
  assert.deepEqual(descending.items.map(item => item.name), ['folder', 'b.txt', 'a.txt']);
  const sorted = sortMetadata(listing.items, SortMode.SIZE_DESC);
  assert.equal(sorted[0].name, 'folder');
  assert.equal(sorted[1].name, 'b.txt');
});

test('智能助手：基于最近访问类型、大文件和未分类文件生成轻量建议', (t) => {
  const root = withSandbox(t);
  const { engine } = engineFor(root);
  engine.createFile(root, 'a.txt', 'x');
  engine.createFile(root, 'b.txt', 'y');
  engine.createFile(root, 'big.mp4', 'not-real-video-but-large-metadata-test');
  const analysis = engine.analyze([root], { largeFileThreshold: 10 });
  const assistant = new AssistantEngine();
  const now = Date.now();
  const recs = assistant.buildRecommendations({
    recent: [
      { path: root + '/a.txt', name: 'a.txt', category: FileCategory.DOCUMENT, size: 1, openedAt: now, rootPath: root },
      { path: root + '/b.txt', name: 'b.txt', category: FileCategory.DOCUMENT, size: 1, openedAt: now, rootPath: root }
    ],
    favorites: [],
    commonFolders: [],
    analysis: analysis,
    rootPath: root,
    rootFileCount: 3,
    now: now
  });
  assert.ok(recs.length > 0 && recs.length <= 4);
  assert.ok(recs.some(item => item.actionType === RecommendationAction.OPEN_SEARCH && item.target === FileCategory.DOCUMENT));
  assert.ok(recs.some(item => item.actionType === RecommendationAction.OPEN_ANALYSIS));
  assert.ok(recs.some(item => item.actionType === RecommendationAction.ORGANIZE_ROOT));

  const emptyRecs = assistant.buildRecommendations({
    recent: [],
    favorites: [],
    commonFolders: [],
    analysis: engine.analyze([root + '/empty-dir']),
    rootPath: root,
    rootFileCount: 0,
    now: now
  });
  assert.equal(emptyRecs.length, 1);
  assert.equal(emptyRecs[0].actionType, RecommendationAction.OPEN_FILES);
});
