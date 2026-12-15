import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@ohos.base';
import {
  CommonFolder,
  FavoriteFile,
  FileMetadata,
  RecentFile,
  StorageRootInfo
} from '../core/CoreTypes';
import {
  basename,
  categoryForName,
  cleanPath,
  isSameOrChild
} from '../core/PathTools';

const KEY_RECENTS = 'recent_files_v1';
const KEY_FAVORITES = 'favorite_files_v1';
const KEY_COMMON_FOLDERS = 'common_folders_v1';
const KEY_EXTERNAL_ROOTS = 'external_roots_v1';
const KEY_DEMO_SEEDED = 'demo_seeded_v1';

/**
 * Data persistence layer. All user-visible access history and favorites are
 * stored as JSON in the app's preferences file; nothing leaves the device.
 */
export class PreferencesService {
  private static store: preferences.Preferences | null = null;

  static init(context: common.Context): void {
    try {
      const options: preferences.Options = { name: 'fileflow_preferences' };
      PreferencesService.store = preferences.getPreferencesSync(context, options);
    } catch (error) {
      PreferencesService.store = null;
    }
  }

  static isAvailable(): boolean {
    return PreferencesService.store !== null;
  }

  private static readString(key: string, fallback: string): string {
    if (PreferencesService.store === null) {
      return fallback;
    }
    try {
      const value = PreferencesService.store.getSync(key, fallback);
      return value as string;
    } catch (error) {
      return fallback;
    }
  }

  private static writeString(key: string, value: string): void {
    if (PreferencesService.store === null) {
      return;
    }
    try {
      PreferencesService.store.putSync(key, value);
      PreferencesService.store.flush().catch((error: BusinessError) => {
      });
    } catch (error) {
      // A failed disk flush must not break the active UI operation.
    }
  }

  private static readBoolean(key: string, fallback: boolean): boolean {
    if (PreferencesService.store === null) {
      return fallback;
    }
    try {
      const value = PreferencesService.store.getSync(key, fallback);
      return value as boolean;
    } catch (error) {
      return fallback;
    }
  }

  private static writeBoolean(key: string, value: boolean): void {
    if (PreferencesService.store === null) {
      return;
    }
    try {
      PreferencesService.store.putSync(key, value);
      PreferencesService.store.flush().catch((error: BusinessError) => {
      });
    } catch (error) {
      // Ignore persistence failure; the session still remains usable.
    }
  }

  // -------------------------------------------------------------------------
  // Recent files
  // -------------------------------------------------------------------------
  static getRecents(): RecentFile[] {
    try {
      const parsed = JSON.parse(PreferencesService.readString(KEY_RECENTS, '[]')) as RecentFile[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (error) {
      return [];
    }
  }

  private static saveRecents(recents: RecentFile[]): void {
    PreferencesService.writeString(KEY_RECENTS, JSON.stringify(recents));
  }

  static addRecent(file: FileMetadata, rootPath: string): void {
    const recents = PreferencesService.getRecents();
    const remaining: RecentFile[] = [];
    for (let i = 0; i < recents.length; i++) {
      if (recents[i].path !== file.path) {
        remaining.push(recents[i]);
      }
    }
    const entry: RecentFile = {
      path: file.path,
      name: file.name,
      category: file.category,
      size: file.size,
      openedAt: Date.now(),
      rootPath: rootPath
    };
    remaining.unshift(entry);
    PreferencesService.saveRecents(remaining.slice(0, 30));
  }

  static setRecents(recents: RecentFile[]): void {
    PreferencesService.saveRecents(recents.slice(0, 30));
  }

  static clearRecents(): void {
    PreferencesService.saveRecents([]);
  }

  // -------------------------------------------------------------------------
  // Favorites
  // -------------------------------------------------------------------------
  static getFavorites(): FavoriteFile[] {
    try {
      const parsed = JSON.parse(PreferencesService.readString(KEY_FAVORITES, '[]')) as FavoriteFile[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (error) {
      return [];
    }
  }

  private static saveFavorites(favorites: FavoriteFile[]): void {
    PreferencesService.writeString(KEY_FAVORITES, JSON.stringify(favorites));
  }

  static isFavorite(path: string): boolean {
    const favorites = PreferencesService.getFavorites();
    for (let i = 0; i < favorites.length; i++) {
      if (favorites[i].path === path) {
        return true;
      }
    }
    return false;
  }

  static addFavorite(file: FileMetadata, rootPath: string): void {
    if (PreferencesService.isFavorite(file.path)) {
      return;
    }
    const favorites = PreferencesService.getFavorites();
    const entry: FavoriteFile = {
      path: file.path,
      name: file.name,
      category: file.category,
      size: file.size,
      addedAt: Date.now(),
      rootPath: rootPath
    };
    favorites.unshift(entry);
    PreferencesService.saveFavorites(favorites.slice(0, 100));
  }

  static removeFavorite(path: string): void {
    const favorites = PreferencesService.getFavorites();
    const remaining: FavoriteFile[] = [];
    for (let i = 0; i < favorites.length; i++) {
      if (favorites[i].path !== path) {
        remaining.push(favorites[i]);
      }
    }
    PreferencesService.saveFavorites(remaining);
  }

  static toggleFavorite(file: FileMetadata, rootPath: string): boolean {
    if (PreferencesService.isFavorite(file.path)) {
      PreferencesService.removeFavorite(file.path);
      return false;
    }
    PreferencesService.addFavorite(file, rootPath);
    return true;
  }

  // -------------------------------------------------------------------------
  // Common folders
  // -------------------------------------------------------------------------
  static getCommonFolders(): CommonFolder[] {
    try {
      const parsed = JSON.parse(PreferencesService.readString(KEY_COMMON_FOLDERS, '[]')) as CommonFolder[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (error) {
      return [];
    }
  }

  private static saveCommonFolders(folders: CommonFolder[]): void {
    PreferencesService.writeString(KEY_COMMON_FOLDERS, JSON.stringify(folders));
  }

  static recordFolder(path: string, rootPath: string, name: string): void {
    const cleanedPath = cleanPath(path);
    const folders = PreferencesService.getCommonFolders();
    let found = false;
    for (let i = 0; i < folders.length; i++) {
      if (folders[i].path === cleanedPath) {
        folders[i].visits += 1;
        folders[i].lastVisitedAt = Date.now();
        folders[i].name = name;
        found = true;
        break;
      }
    }
    if (!found) {
      folders.unshift({
        path: cleanedPath,
        name: name,
        rootPath: rootPath,
        visits: 1,
        lastVisitedAt: Date.now()
      });
    }
    folders.sort((left: CommonFolder, right: CommonFolder): number => right.lastVisitedAt - left.lastVisitedAt);
    PreferencesService.saveCommonFolders(folders.slice(0, 8));
  }

  // -------------------------------------------------------------------------
  // External roots
  // -------------------------------------------------------------------------
  static getExternalRoots(): StorageRootInfo[] {
    try {
      const parsed = JSON.parse(PreferencesService.readString(KEY_EXTERNAL_ROOTS, '[]')) as StorageRootInfo[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (error) {
      return [];
    }
  }

  static saveExternalRoots(roots: StorageRootInfo[]): void {
    PreferencesService.writeString(KEY_EXTERNAL_ROOTS, JSON.stringify(roots));
  }

  // -------------------------------------------------------------------------
  // Demo seeding flag
  // -------------------------------------------------------------------------
  static isDemoSeeded(): boolean {
    return PreferencesService.readBoolean(KEY_DEMO_SEEDED, false);
  }

  static setDemoSeeded(value: boolean): void {
    PreferencesService.writeBoolean(KEY_DEMO_SEEDED, value);
  }

  // -------------------------------------------------------------------------
  // Path migration for rename / move / delete operations
  // -------------------------------------------------------------------------
  private static migratedPath(prefix: string, newPrefix: string, path: string): string {
    return newPrefix + path.substring(prefix.length);
  }

  private static migrateRecordPath(recordPath: string, prefix: string, newPrefix: string): string {
    return PreferencesService.migratedPath(prefix, newPrefix, cleanPath(recordPath));
  }

  static replacePathPrefix(oldPrefix: string, newPrefix: string): void {
    const prefix = cleanPath(oldPrefix);
    const replacement = cleanPath(newPrefix);
    let changed = false;

    const recents = PreferencesService.getRecents();
    for (let i = 0; i < recents.length; i++) {
      if (isSameOrChild(prefix, recents[i].path)) {
        const exact = cleanPath(recents[i].path) === prefix;
        recents[i].path = PreferencesService.migrateRecordPath(recents[i].path, prefix, replacement);
        if (exact) {
          recents[i].name = basename(replacement);
          recents[i].category = categoryForName(recents[i].name);
        }
        changed = true;
      }
    }
    if (changed) {
      PreferencesService.saveRecents(recents);
    }

    changed = false;
    const favorites = PreferencesService.getFavorites();
    for (let i = 0; i < favorites.length; i++) {
      if (isSameOrChild(prefix, favorites[i].path)) {
        const exact = cleanPath(favorites[i].path) === prefix;
        favorites[i].path = PreferencesService.migrateRecordPath(favorites[i].path, prefix, replacement);
        if (exact) {
          favorites[i].name = basename(replacement);
          favorites[i].category = categoryForName(favorites[i].name);
        }
        changed = true;
      }
    }
    if (changed) {
      PreferencesService.saveFavorites(favorites);
    }

    changed = false;
    const folders = PreferencesService.getCommonFolders();
    for (let i = 0; i < folders.length; i++) {
      if (isSameOrChild(prefix, folders[i].path)) {
        const exact = cleanPath(folders[i].path) === prefix;
        folders[i].path = PreferencesService.migrateRecordPath(folders[i].path, prefix, replacement);
        if (exact) {
          folders[i].name = basename(replacement);
        }
        changed = true;
      }
    }
    if (changed) {
      PreferencesService.saveCommonFolders(folders);
    }
  }

  static removePathPrefix(prefixToRemove: string): void {
    const prefix = cleanPath(prefixToRemove);
    const recents = PreferencesService.getRecents();
    const keptRecents: RecentFile[] = [];
    for (let i = 0; i < recents.length; i++) {
      if (!isSameOrChild(prefix, recents[i].path)) {
        keptRecents.push(recents[i]);
      }
    }
    PreferencesService.saveRecents(keptRecents);

    const favorites = PreferencesService.getFavorites();
    const keptFavorites: FavoriteFile[] = [];
    for (let i = 0; i < favorites.length; i++) {
      if (!isSameOrChild(prefix, favorites[i].path)) {
        keptFavorites.push(favorites[i]);
      }
    }
    PreferencesService.saveFavorites(keptFavorites);

    const folders = PreferencesService.getCommonFolders();
    const keptFolders: CommonFolder[] = [];
    for (let i = 0; i < folders.length; i++) {
      if (!isSameOrChild(prefix, folders[i].path)) {
        keptFolders.push(folders[i]);
      }
    }
    PreferencesService.saveCommonFolders(keptFolders);
  }

  static replaceFavoriteEntry(entry: FavoriteFile): void {
    const favorites = PreferencesService.getFavorites();
    for (let i = 0; i < favorites.length; i++) {
      if (favorites[i].path === entry.path) {
        favorites[i] = entry;
        break;
      }
    }
    PreferencesService.saveFavorites(favorites);
  }
}
