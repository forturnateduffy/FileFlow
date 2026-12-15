import promptAction from '@ohos.promptAction';
import router from '@ohos.router';
import { BusinessError } from '@ohos.base';
import { FileCategory, FileFlowError, FileMetadata } from '../core/CoreTypes';
import { KEY_PREVIEW_PATH } from './AppKeys';

export const COLOR_PRIMARY = '#2563EB';
export const COLOR_PRIMARY_DARK = '#1D4ED8';
export const COLOR_PRIMARY_LIGHT = '#EAF2FF';
export const COLOR_BG = '#F4F8FF';
export const COLOR_CARD = '#FFFFFF';
export const COLOR_TEXT = '#0F172A';
export const COLOR_TEXT_SECONDARY = '#64748B';
export const COLOR_TEXT_TERTIARY = '#94A3B8';
export const COLOR_BORDER = '#E7EEF9';
export const COLOR_SUCCESS = '#10B981';
export const COLOR_WARNING = '#F59E0B';
export const COLOR_DANGER = '#EF4444';
export const COLOR_VIDEO = '#8B5CF6';
export const COLOR_ARCHIVE = '#06B6D4';
export const COLOR_FOLDER_BG = '#FFF5E2';
export const COLOR_INPUT_BG = '#F5F8FE';
export const COLOR_SOFT_BLUE = '#EEF5FF';
export const CARD_SHADOW = '#120F172A';

export function categoryIcon(category: FileCategory): Resource {
  switch (category) {
    case FileCategory.IMAGE:
      return $r('app.media.ic_image');
    case FileCategory.VIDEO:
      return $r('app.media.ic_video');
    case FileCategory.AUDIO:
      return $r('app.media.ic_audio');
    case FileCategory.DOCUMENT:
      return $r('app.media.ic_document');
    case FileCategory.ARCHIVE:
      return $r('app.media.ic_archive');
    default:
      return $r('app.media.ic_other');
  }
}

export function categoryColor(category: FileCategory): string {
  switch (category) {
    case FileCategory.IMAGE:
      return '#3B82F6';
    case FileCategory.VIDEO:
      return COLOR_VIDEO;
    case FileCategory.AUDIO:
      return COLOR_SUCCESS;
    case FileCategory.DOCUMENT:
      return COLOR_WARNING;
    case FileCategory.ARCHIVE:
      return COLOR_ARCHIVE;
    default:
      return COLOR_TEXT_SECONDARY;
  }
}

export function categoryTint(category: FileCategory): string {
  switch (category) {
    case FileCategory.IMAGE:
      return '#EAF3FF';
    case FileCategory.VIDEO:
      return '#F3EDFF';
    case FileCategory.AUDIO:
      return '#E8FBF2';
    case FileCategory.DOCUMENT:
      return '#FFF6E6';
    case FileCategory.ARCHIVE:
      return '#E6F9FC';
    default:
      return '#EFF4FA';
  }
}

export function fileItemIcon(item: FileMetadata): Resource {
  if (item.isDirectory) {
    return $r('app.media.ic_folder');
  }
  return categoryIcon(item.category);
}

export function itemTintColor(item: FileMetadata): string {
  if (item.isDirectory) {
    return COLOR_FOLDER_BG;
  }
  return categoryTint(item.category);
}

export function toastMessage(message: string): void {
  try {
    promptAction.showToast({ message: message, duration: 2000 });
  } catch (error) {
    // A toast failure must never interrupt the actual file operation.
  }
}

export function readableError(error: Error): string {
  if (error instanceof FileFlowError) {
    return error.message;
  }
  if (error.message !== undefined && error.message.length > 0) {
    return error.message;
  }
  return '操作失败，请稍后重试';
}

/**
 * Opens the preview page for an authorized file. The path travels through
 * AppStorage so the Preview page does not need to parse loosely typed router
 * parameters.
 */
export function openPreviewPage(path: string): void {
  AppStorage.setOrCreate(KEY_PREVIEW_PATH, path);
  router.pushUrl({ url: 'pages/Preview' }).catch((error: BusinessError) => {
    toastMessage('无法打开预览：' + error.message);
  });
}
