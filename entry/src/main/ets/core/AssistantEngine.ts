import {
  AssistantContext,
  FileCategory,
  Recommendation,
  RecommendationAction
} from './CoreTypes';
import { categoryLabel } from './CoreTypes';
import { formatBytes } from './PathTools';

function categoryRecommendation(context: AssistantContext): Recommendation | null {
  if (context.recent.length < 2) {
    return null;
  }
  const counts: number[] = [0, 0, 0, 0, 0, 0];
  const order: FileCategory[] = [
    FileCategory.IMAGE, FileCategory.VIDEO, FileCategory.AUDIO,
    FileCategory.DOCUMENT, FileCategory.ARCHIVE, FileCategory.OTHER
  ];
  for (let i = 0; i < context.recent.length; i++) {
    const index = order.indexOf(context.recent[i].category);
    if (index >= 0) {
      counts[index]++;
    }
  }
  let bestIndex = 0;
  for (let i = 1; i < counts.length; i++) {
    if (counts[i] > counts[bestIndex]) {
      bestIndex = i;
    }
  }
  if (counts[bestIndex] === 0) {
    return null;
  }
  const bestCategory = order[bestIndex];
  return {
    id: 'recent-category',
    title: '你最近常看' + categoryLabel(bestCategory) + '文件',
    detail: '最近有 ' + counts[bestIndex].toString() + ' 次访问属于该类型，打开搜索即可按类型继续浏览。',
    actionLabel: '查看同类文件',
    actionType: RecommendationAction.OPEN_SEARCH,
    target: bestCategory
  };
}

/**
 * Local, deterministic "intelligence". No network, no LLM, no hidden uploads:
 * recommendations are derived only from local metadata and access history.
 */
export class AssistantEngine {
  buildRecommendations(context: AssistantContext): Recommendation[] {
    const result: Recommendation[] = [];
    const categoryRec = categoryRecommendation(context);
    if (categoryRec !== null) {
      result.push(categoryRec);
    }

    if (context.analysis !== null) {
      const analysis = context.analysis;
      if (analysis.largeFiles.length > 0) {
        result.push({
          id: 'large-files',
          title: '发现 ' + analysis.largeFiles.length.toString() + ' 个大文件',
          detail: '最大文件为 ' + analysis.largeFiles[0].name + '，共 ' +
            formatBytes(analysis.largeFiles[0].size) + '。建议检查是否需要保留或归档。',
          actionLabel: '查看存储分析',
          actionType: RecommendationAction.OPEN_ANALYSIS,
          target: 'large'
        });
      }
      if (analysis.staleFileCount > 0) {
        result.push({
          id: 'stale-files',
          title: '有 ' + analysis.staleFileCount.toString() + ' 个文件超过 30 天未修改',
          detail: '合计 ' + formatBytes(analysis.staleBytes) + '，可以考虑归档或清理，释放空间。',
          actionLabel: '查看可清理项',
          actionType: RecommendationAction.OPEN_ANALYSIS,
          target: 'cleanup'
        });
      }
      if (context.rootFileCount >= 2) {
        result.push({
          id: 'organize-root',
          title: '根目录还有 ' + context.rootFileCount.toString() + ' 个文件未分类',
          detail: '可以按图片、视频、音频、文档、压缩包和其他六类自动归档，所有重名文件都会自动编号。',
          actionLabel: '一键智能整理',
          actionType: RecommendationAction.ORGANIZE_ROOT,
          target: context.rootPath
        });
      }
    }

    if (result.length === 0) {
      if (context.favorites.length > 0) {
        result.push({
          id: 'favorites',
          title: '收藏夹里已有 ' + context.favorites.length.toString() + ' 个文件',
          detail: '收藏夹适合放置需要反复查看的重要资料。',
          actionLabel: '查看收藏',
          actionType: RecommendationAction.OPEN_FAVORITES,
          target: ''
        });
      } else {
        result.push({
          id: 'start',
          title: '从导入或整理文件开始',
          detail: '浏览应用空间中的示例文件，或从系统文件选择器导入文件，FileFlow 会根据本地元数据给出建议。',
          actionLabel: '去文件浏览',
          actionType: RecommendationAction.OPEN_FILES,
          target: context.rootPath
        });
      }
    }
    return result.slice(0, 4);
  }
}
