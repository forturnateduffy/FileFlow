import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import { FileFlowEngine } from '../core/FileFlowEngine';
import { StorageRootInfo } from '../core/CoreTypes';
import { isSameOrChild, joinPath, cleanPath } from '../core/PathTools';
import { OhosFsAdapter } from './OhosFsAdapter';
import { PreferencesService } from './PreferencesService';

/**
 * Application context and root registry shared by all service and view layers.
 * The app root is the sandbox folder "我的文件"; anything else must be selected
 * and authorized by the user through the system file picker.
 */
export class AppServices {
  static context: common.UIAbilityContext | null = null;
  static filesDir: string = '';
  static cacheDir: string = '';
  static userRoot: string = '';
  static initialized: boolean = false;
  private static engineInstance: FileFlowEngine = new FileFlowEngine(new OhosFsAdapter());
  private static externalRoots: StorageRootInfo[] = [];

  static init(context: common.UIAbilityContext): void {
    if (AppServices.initialized) {
      return;
    }
    AppServices.context = context;
    AppServices.filesDir = cleanPath(context.filesDir);
    AppServices.cacheDir = cleanPath(context.cacheDir);
    AppServices.userRoot = joinPath(AppServices.filesDir, '我的文件');
    PreferencesService.init(context);
    AppServices.externalRoots = PreferencesService.getExternalRoots();
    try {
      if (!fs.accessSync(AppServices.userRoot)) {
        fs.mkdirSync(AppServices.userRoot);
      }
    } catch (error) {
      // The first list call will surface a readable error to the UI.
    }
    AppServices.initialized = true;
  }

  static getEngine(): FileFlowEngine {
    return AppServices.engineInstance;
  }

  static requireContext(): common.UIAbilityContext {
    if (AppServices.context === null) {
      throw new Error('应用上下文尚未初始化');
    }
    return AppServices.context;
  }

  static getExternalRoots(): StorageRootInfo[] {
    return AppServices.externalRoots.slice();
  }

  static addExternalRoot(root: StorageRootInfo, persist: boolean): void {
    const cleaned = cleanPath(root.path);
    const roots = AppServices.externalRoots;
    let found = false;
    for (let i = 0; i < roots.length; i++) {
      if (cleanPath(roots[i].path) === cleaned) {
        roots[i] = root;
        found = true;
        break;
      }
    }
    if (!found) {
      roots.push(root);
    }
    if (persist) {
      PreferencesService.saveExternalRoots(AppServices.externalRoots);
    }
  }

  static removeExternalRoot(path: string): void {
    const cleaned = cleanPath(path);
    const remaining: StorageRootInfo[] = [];
    for (let i = 0; i < AppServices.externalRoots.length; i++) {
      if (cleanPath(AppServices.externalRoots[i].path) !== cleaned) {
        remaining.push(AppServices.externalRoots[i]);
      }
    }
    AppServices.externalRoots = remaining;
    PreferencesService.saveExternalRoots(remaining);
  }

  static getRoots(): StorageRootInfo[] {
    const roots: StorageRootInfo[] = [
      { id: 'app', name: '应用空间', path: AppServices.userRoot, external: false }
    ];
    for (let i = 0; i < AppServices.externalRoots.length; i++) {
      roots.push(AppServices.externalRoots[i]);
    }
    return roots;
  }

  static findRootForPath(path: string): StorageRootInfo | null {
    const roots = AppServices.getRoots();
    let best: StorageRootInfo | null = null;
    let bestLength = -1;
    const target = cleanPath(path);
    for (let i = 0; i < roots.length; i++) {
      if (isSameOrChild(roots[i].path, target) && roots[i].path.length > bestLength) {
        best = roots[i];
        bestLength = roots[i].path.length;
      }
    }
    return best;
  }

  static rootNameForPath(path: string): string {
    const root = AppServices.findRootForPath(path);
    return root === null ? '' : root.name;
  }

  static toFileUri(path: string): string {
    if (path.startsWith('file://')) {
      return path;
    }
    return fileUri.getUriFromPath(path);
  }
}
