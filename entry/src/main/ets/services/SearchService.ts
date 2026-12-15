import {
  FileCategory,
  SearchResult
} from '../core/CoreTypes';
import { AppServices } from './AppServices';

/**
 * Search and category browsing service. The scan covers the app's managed
 * "我的文件" root plus every folder the user explicitly authorized.
 */
export class SearchService {
  static search(keyword: string, category: FileCategory | null, limit: number = 200): SearchResult {
    const roots = AppServices.getRoots();
    const paths: string[] = [];
    for (let i = 0; i < roots.length; i++) {
      paths.push(roots[i].path);
    }
    return AppServices.getEngine().search(paths, keyword, category, limit);
  }

  static scopeLabel(): string {
    const externalCount = AppServices.getExternalRoots().length;
    if (externalCount === 0) {
      return '应用空间';
    }
    return '应用空间 + ' + externalCount.toString() + ' 个授权目录';
  }
}
