import { FileCategory, FileFlowError, FileFlowErrorCode } from '../core/CoreTypes';

/**
 * Path helpers that work for both local sandbox paths and picker-returned
 * file:// URIs. Paths are handled in a POSIX-like form with '/' separators.
 */

const IMAGE_EXTENSIONS: string[] = [
  'jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp', 'svg', 'heic', 'heif', 'tif', 'tiff', 'raw'
];
const VIDEO_EXTENSIONS: string[] = [
  'mp4', 'mov', 'mkv', 'avi', 'webm', 'flv', 'wmv', 'm4v', '3gp', 'mpeg', 'mpg', 'ts'
];
const AUDIO_EXTENSIONS: string[] = [
  'mp3', 'wav', 'flac', 'aac', 'ogg', 'm4a', 'wma', 'amr', 'opus', 'mid', 'midi', 'ape'
];
const DOCUMENT_EXTENSIONS: string[] = [
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md', 'json', 'xml', 'rtf',
  'csv', 'html', 'htm', 'yaml', 'yml', 'ini', 'epub', 'pages', 'numbers', 'key'
];
const ARCHIVE_EXTENSIONS: string[] = [
  'zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz', 'zst', 'iso', 'jar'
];

export const TEMP_EXTENSIONS: string[] = ['tmp', 'bak', 'log', 'cache', 'part', 'download'];

export function toSlashes(path: string): string {
  return path.replace(/\\/g, '/');
}

export function cleanPath(path: string): string {
  let value = toSlashes(path);
  while (value.length > 1 && value.endsWith('/') && !value.endsWith('://')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

export function basename(path: string): string {
  const value = cleanPath(path);
  if (value === '/' || value === '') {
    return value;
  }
  const index = value.lastIndexOf('/');
  return index >= 0 ? value.substring(index + 1) : value;
}

export function dirname(path: string): string {
  const value = cleanPath(path);
  const index = value.lastIndexOf('/');
  if (index < 0) {
    return '.';
  }
  if (index === 0) {
    return '/';
  }
  return value.substring(0, index);
}

export function joinPath(base: string, name: string): string {
  const left = cleanPath(base);
  const right = name.replace(/\\/g, '/');
  if (left === '') {
    return right;
  }
  if (left === '/') {
    return '/' + right;
  }
  return left + '/' + right;
}

export function isSameOrChild(parent: string, child: string): boolean {
  const p = cleanPath(parent);
  const c = cleanPath(child);
  if (p === c) {
    return true;
  }
  if (p === '/') {
    return c.startsWith('/');
  }
  return c.startsWith(p + '/');
}

/**
 * Returns the path of child relative to root, or null when child is outside
 * root. A returned empty string means child === root.
 */
export function relativeToRoot(root: string, child: string): string | null {
  const r = cleanPath(root);
  const c = cleanPath(child);
  if (r === c) {
    return '';
  }
  if (r === '/') {
    return c.startsWith('/') ? c.substring(1) : null;
  }
  if (c.startsWith(r + '/')) {
    return c.substring(r.length + 1);
  }
  return null;
}

export function splitPath(path: string): string[] {
  const result: string[] = [];
  const normalized = cleanPath(path);
  const pieces = normalized.split('/');
  for (let i = 0; i < pieces.length; i++) {
    if (pieces[i].length > 0) {
      result.push(pieces[i]);
    }
  }
  return result;
}

export function extensionOf(name: string): string {
  const dot = name.lastIndexOf('.');
  if (dot <= 0 || dot === name.length - 1) {
    return '';
  }
  return name.substring(dot + 1).toLowerCase();
}

export function categoryForName(name: string): FileCategory {
  const ext = extensionOf(name);
  if (IMAGE_EXTENSIONS.indexOf(ext) >= 0) {
    return FileCategory.IMAGE;
  }
  if (VIDEO_EXTENSIONS.indexOf(ext) >= 0) {
    return FileCategory.VIDEO;
  }
  if (AUDIO_EXTENSIONS.indexOf(ext) >= 0) {
    return FileCategory.AUDIO;
  }
  if (DOCUMENT_EXTENSIONS.indexOf(ext) >= 0) {
    return FileCategory.DOCUMENT;
  }
  if (ARCHIVE_EXTENSIONS.indexOf(ext) >= 0) {
    return FileCategory.ARCHIVE;
  }
  return FileCategory.OTHER;
}

export function isTextPreviewable(name: string): boolean {
  const ext = extensionOf(name);
  return ['txt', 'md', 'json', 'xml', 'csv', 'log', 'ini', 'yaml', 'yml', 'js', 'ts', 'ets',
    'java', 'py', 'html', 'htm', 'css', 'sh', 'bat', 'c', 'cpp', 'h', 'properties'].indexOf(ext) >= 0;
}

export function isTempCandidate(name: string): boolean {
  if (name.startsWith('~$') || name === 'Thumbs.db' || name === '.DS_Store') {
    return true;
  }
  return TEMP_EXTENSIONS.indexOf(extensionOf(name)) >= 0;
}

export function validateEntryName(name: string): void {
  if (name.length === 0) {
    throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称不能为空');
  }
  if (name !== name.trim()) {
    throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称首尾不能包含空格');
  }
  if (name === '.' || name === '..') {
    throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称不能为 . 或 ..');
  }
  if (name.length > 128) {
    throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称不能超过 128 个字符');
  }
  const forbidden = '\\/:*?"<>|';
  for (let i = 0; i < name.length; i++) {
    const ch = name.charAt(i);
    if (forbidden.indexOf(ch) >= 0) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称不能包含 \\ / : * ? " < > |');
    }
    const code = name.charCodeAt(i);
    if (code < 32 || code === 127) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_NAME, '名称不能包含控制字符');
    }
  }
}

/**
 * Makes an externally supplied filename safe for creating a new entry in the
 * app's managed space. Used for files imported through the system picker.
 */
export function sanitizeEntryName(name: string, fallback: string = '导入文件'): string {
  let value = name.trim();
  const forbidden = '\\/:*?"<>|';
  let sanitized = '';
  for (let i = 0; i < value.length; i++) {
    const ch = value.charAt(i);
    if (forbidden.indexOf(ch) >= 0) {
      sanitized += '_';
    } else if (ch.charCodeAt(0) >= 32 && ch.charCodeAt(0) !== 127) {
      sanitized += ch;
    }
  }
  sanitized = sanitized.trim();
  if (sanitized.length === 0 || sanitized === '.' || sanitized === '..') {
    sanitized = fallback;
  }
  if (sanitized.length > 128) {
    const dot = sanitized.lastIndexOf('.');
    if (dot > 0 && sanitized.length - dot <= 16) {
      sanitized = sanitized.substring(0, 128 - (sanitized.length - dot)) + sanitized.substring(dot);
    } else {
      sanitized = sanitized.substring(0, 128);
    }
  }
  return sanitized;
}

export function mimeTypeForName(name: string): string {
  const ext = extensionOf(name);
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'svg':
      return 'image/svg+xml';
    case 'mp4':
      return 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case 'mp3':
      return 'audio/mpeg';
    case 'wav':
      return 'audio/wav';
    case 'pdf':
      return 'application/pdf';
    case 'txt':
    case 'md':
    case 'log':
      return 'text/plain';
    case 'json':
      return 'application/json';
    case 'zip':
      return 'application/zip';
    default:
      return 'application/octet-stream';
  }
}

export function formatBytes(bytes: number): string {
  if (bytes < 0 || !isFinite(bytes)) {
    return '0 B';
  }
  if (bytes < 1024) {
    return Math.round(bytes).toString() + ' B';
  }
  const units = ['KB', 'MB', 'GB', 'TB'];
  let value = bytes / 1024;
  let unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value = value / 1024;
    unitIndex++;
  }
  const digits = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return value.toFixed(digits) + ' ' + units[unitIndex];
}

function pad2(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

export function formatDateTime(timestampMs: number): string {
  if (timestampMs <= 0 || !isFinite(timestampMs)) {
    return '--';
  }
  const date = new Date(timestampMs);
  const year = date.getFullYear();
  const month = pad2(date.getMonth() + 1);
  const day = pad2(date.getDate());
  const hour = pad2(date.getHours());
  const minute = pad2(date.getMinutes());
  return year + '-' + month + '-' + day + ' ' + hour + ':' + minute;
}

export function formatRelativeTime(timestampMs: number, now: number): string {
  if (timestampMs <= 0) {
    return '未知时间';
  }
  const diff = now - timestampMs;
  if (diff < 60000) {
    return '刚刚';
  }
  if (diff < 3600000) {
    return Math.floor(diff / 60000).toString() + ' 分钟前';
  }
  if (diff < 86400000) {
    return Math.floor(diff / 3600000).toString() + ' 小时前';
  }
  if (diff < 30 * 86400000) {
    return Math.floor(diff / 86400000).toString() + ' 天前';
  }
  return formatDateTime(timestampMs).substring(0, 10);
}

export function categoryFolderName(category: FileCategory): string {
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
