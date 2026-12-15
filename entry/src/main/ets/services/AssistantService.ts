import {
  AssistantContext,
  CommonFolder,
  FavoriteFile,
  Recommendation,
  RecentFile,
  StorageAnalysis
} from '../core/CoreTypes';
import { AssistantEngine } from '../core/AssistantEngine';
import { AppServices } from './AppServices';
import { PreferencesService } from './PreferencesService';
import { StorageService } from './StorageService';
import { OrganizeResult } from '../core/CoreTypes';
import { FileManagerService } from './FileManagerService';

export interface AssistantSnapshot {
  recent: RecentFile[];
  favorites: FavoriteFile[];
  commonFolders: CommonFolder[];
  recommendations: Recommendation[];
  analysis: StorageAnalysis;
  rootFileCount: number;
}

/**
 * Assistant service: combines persisted access history with storage metadata and
 * runs the deterministic local recommendation rules. No network or LLM call is
 * involved.
 */
export class AssistantService {
  static getSnapshot(): AssistantSnapshot {
    const analysis = StorageService.analyzeAppSpace();
    const recent = PreferencesService.getRecents();
    const favorites = PreferencesService.getFavorites();
    const commonFolders = PreferencesService.getCommonFolders();
    let rootFileCount = 0;
    try {
      rootFileCount = AppServices.getEngine().list(AppServices.userRoot).fileCount;
    } catch (error) {
      rootFileCount = 0;
    }
    const context: AssistantContext = {
      recent: recent,
      favorites: favorites,
      commonFolders: commonFolders,
      analysis: analysis,
      rootPath: AppServices.userRoot,
      rootFileCount: rootFileCount,
      now: Date.now()
    };
    const engine = new AssistantEngine();
    const recommendations = engine.buildRecommendations(context);
    return {
      recent: recent,
      favorites: favorites,
      commonFolders: commonFolders,
      recommendations: recommendations,
      analysis: analysis,
      rootFileCount: rootFileCount
    };
  }

  static clearRecents(): void {
    PreferencesService.clearRecents();
  }

  static removeFavorite(path: string): void {
    PreferencesService.removeFavorite(path);
  }

  static organizeRoot(): OrganizeResult {
    return FileManagerService.organizeRoot();
  }
}
