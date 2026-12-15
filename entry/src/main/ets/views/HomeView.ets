import {
  CategoryUsage,
  FileCategory,
  FileMetadata,
  RecentFile,
  StorageAnalysis
} from '../core/CoreTypes';
import {
  formatBytes,
  formatRelativeTime
} from '../core/PathTools';
import { SectionHeader, EmptyState } from '../components/CommonComponents';
import { FileRow } from '../components/FileItems';
import { CategoryBar } from '../components/CategoryBar';
import {
  COLOR_BG,
  COLOR_CARD,
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  CARD_SHADOW,
  categoryColor,
  categoryIcon,
  categoryTint,
  openPreviewPage,
  readableError
} from '../common/UiConstants';
import {
  KEY_ASSISTANT_SECTION,
  KEY_BROWSER_PATH,
  KEY_BROWSER_ROOT,
  KEY_BROWSER_ROOT_NAME,
  KEY_SEARCH_CATEGORY,
  KEY_SEARCH_KEYWORD,
  TAB_ANALYSIS,
  TAB_ASSISTANT,
  TAB_FILES,
  TAB_SEARCH
} from '../common/AppKeys';
import { PreferencesService } from '../services/PreferencesService';
import { PartitionInfo, StorageService } from '../services/StorageService';
import { AppServices } from '../services/AppServices';

function emptyStorageAnalysis(): StorageAnalysis {
  return {
    roots: [],
    totalBytes: 0,
    fileCount: 0,
    directoryCount: 0,
    categories: [],
    largeFiles: [],
    staleFiles: [],
    staleFileCount: 0,
    staleBytes: 0,
    largeFileThreshold: 0,
    scanned: 0,
    truncated: false,
    skippedRoots: [],
    skippedCount: 0
  };
}

function recentToMetadata(recent: RecentFile): FileMetadata {
  return {
    path: recent.path,
    name: recent.name,
    isDirectory: false,
    size: recent.size,
    mtime: recent.openedAt,
    category: recent.category
  };
}

@Component
export struct HomeView {
  onNavigate: (tab: number) => void = () => {
  };
  @StorageProp('windowWidth') windowWidth: number = 360;
  @StorageProp('dataRevision') @Watch('onDataRevision') dataRevision: number = 0;
  @State analysis: StorageAnalysis = emptyStorageAnalysis();
  @State partition: PartitionInfo | null = null;
  @State recents: RecentFile[] = [];
  @State favoritesCount: number = 0;
  @State errorText: string = '';

  aboutToAppear(): void {
    this.loadData();
  }

  onDataRevision(): void {
    this.loadData();
  }

  private loadData(): void {
    try {
      this.analysis = StorageService.analyzeAppSpace();
      this.partition = StorageService.getPartitionInfo();
      this.recents = PreferencesService.getRecents().slice(0, 4);
      this.favoritesCount = PreferencesService.getFavorites().length;
      this.errorText = '';
    } catch (error) {
      this.errorText = readableError(error as Error);
    }
  }

  private goFiles(): void {
    this.onNavigate(TAB_FILES);
  }

  private openCategory(category: FileCategory): void {
    AppStorage.setOrCreate(KEY_SEARCH_KEYWORD, '');
    AppStorage.setOrCreate(KEY_SEARCH_CATEGORY, category);
    this.onNavigate(TAB_SEARCH);
  }

  private openRecents(): void {
    AppStorage.setOrCreate(KEY_ASSISTANT_SECTION, 0);
    this.onNavigate(TAB_ASSISTANT);
  }

  private topCategorySummary(): string {
    const parts: string[] = [];
    for (let i = 0; i < this.analysis.categories.length; i++) {
      const usage = this.analysis.categories[i];
      if (usage.bytes > 0) {
        parts.push(usage.label + ' ' + Math.round(usage.ratio * 100).toString() + '%');
      }
    }
    if (parts.length === 0) {
      return '暂无文件占用';
    }
    return '主要占用：' + parts.slice(0, 2).join(' · ');
  }

  private paddingHorizontal(): number {
    return this.windowWidth >= 720 ? 28 : 16;
  }

  @Builder
  QuickAction(icon: Resource, label: string, tint: string, tab: number) {
    Column({ space: 8 }) {
      Stack() {
        Image(icon)
          .width(23)
          .height(23)
      }
      .width(42)
      .height(42)
      .borderRadius(14)
      .backgroundColor(tint)

      Text(label)
        .fontSize(12)
        .fontColor(COLOR_TEXT)
        .fontWeight(FontWeight.Medium)
    }
    .layoutWeight(1)
    .height(92)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(COLOR_CARD)
    .borderRadius(18)
    .shadow({ radius: 12, color: CARD_SHADOW, offsetX: 0, offsetY: 4 })
    .onClick(() => {
      this.onNavigate(tab);
    })
  }

  @Builder
  MetricCell(value: string, label: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(this.windowWidth >= 500 ? 19 : 17)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .maxLines(1)
      Text(label)
        .fontSize(11)
        .fontColor('#D9FFFFFF')
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor('#22FFFFFF')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  CategoryCard(usage: CategoryUsage) {
    Column({ space: 6 }) {
      Row() {
        Stack() {
          Image(categoryIcon(usage.category))
            .width(22)
            .height(22)
        }
        .width(40)
        .height(40)
        .borderRadius(13)
        .backgroundColor(categoryTint(usage.category))
        Blank()
        Image($r('app.media.ic_chevron_right'))
          .width(14)
          .height(14)
          .opacity(0.45)
      }
      .width('100%')

      Text(usage.label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
        .width('100%')
      Text(usage.fileCount.toString() + ' 个文件')
        .fontSize(11)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width('100%')
      Text(formatBytes(usage.bytes))
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(categoryColor(usage.category))
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(COLOR_CARD)
    .borderRadius(18)
    .shadow({ radius: 12, color: CARD_SHADOW, offsetX: 0, offsetY: 4 })
    .onClick(() => {
      this.openCategory(usage.category);
    })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        if (this.errorText.length > 0) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_info'))
              .width(18)
              .height(18)
            Text(this.errorText)
              .fontSize(12)
              .fontColor(COLOR_DANGER)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .borderRadius(14)
          .backgroundColor('#FFF1F1')
        }

        Column({ space: 18 }) {
          Row({ space: 12 }) {
            Image($r('app.media.entry_icon'))
              .width(48)
              .height(48)
              .borderRadius(15)
              .border({ width: 2, color: '#55FFFFFF' })
            Column({ space: 4 }) {
              Text('FileFlow')
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
              Text('智能文件管家 · 让文件有序流动')
                .fontSize(13)
                .fontColor('#D9FFFFFF')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 10 }) {
            this.MetricCell(formatBytes(this.analysis.totalBytes), '应用空间已用')
            this.MetricCell(this.analysis.fileCount.toString(), '文件')
            this.MetricCell(this.analysis.directoryCount.toString(), '文件夹')
          }
          .width('100%')

          Row({ space: 6 }) {
            Image($r('app.media.ic_shield'))
              .width(15)
              .height(15)
              .opacity(0.9)
            Text('本地智能 · 文件不会上传云端')
              .fontSize(11)
              .fontColor('#D9FFFFFF')
            Blank()
            if (this.favoritesCount > 0) {
              Text('收藏 ' + this.favoritesCount.toString())
                .fontSize(11)
                .fontColor('#D9FFFFFF')
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding(20)
        .borderRadius(26)
        .linearGradient({
          angle: 135,
          colors: [['#2563EB', 0.0], ['#2B7CF6', 0.52], ['#38BDF8', 1.0]]
        })
        .shadow({ radius: 22, color: '#332563EB', offsetX: 0, offsetY: 10 })

        Row({ space: 8 }) {
          this.QuickAction($r('app.media.ic_files'), '文件浏览', '#FFF5E2', TAB_FILES)
          this.QuickAction($r('app.media.ic_search'), '智能搜索', '#EAF3FF', TAB_SEARCH)
          this.QuickAction($r('app.media.ic_analysis'), '存储分析', '#E8FBF2', TAB_ANALYSIS)
          this.QuickAction($r('app.media.ic_assistant'), '智能助手', '#F3EDFF', TAB_ASSISTANT)
        }
        .width('100%')

        Column({ space: 12 }) {
          SectionHeader({
            title: '存储概览',
            actionLabel: '查看分析',
            onAction: () => {
              this.onNavigate(TAB_ANALYSIS);
            }
          })
          Row() {
            Column({ space: 3 }) {
              Text('应用专属空间')
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
              Text(formatBytes(this.analysis.totalBytes))
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Text('filesDir + cacheDir · 不含整机其他数据')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Column({ space: 2 }) {
              Text(this.analysis.fileCount.toString())
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_PRIMARY)
              Text('个文件')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
          }
          .width('100%')

          CategoryBar({ data: this.analysis.categories, barHeight: 12 })
          Text(this.topCategorySummary())
            .fontSize(12)
            .fontColor(COLOR_TEXT_SECONDARY)
            .width('100%')
        }
        .width('100%')
        .padding(18)
        .backgroundColor(COLOR_CARD)
        .borderRadius(22)
        .shadow({ radius: 16, color: CARD_SHADOW, offsetX: 0, offsetY: 6 })
        .alignItems(HorizontalAlign.Start)

        if (this.partition !== null) {
          Column({ space: 10 }) {
            Row() {
              Text('设备数据分区')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Blank()
              Text('系统接口 · 非本应用配额')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .width('100%')

            Progress({
              value: (this.partition === null ? 0 : this.partition.usedRatio * 100),
              total: 100,
              type: ProgressType.Linear
            })
              .width('100%')
              .height(8)
              .color(COLOR_PRIMARY)
              .backgroundColor('#EAF1FA')
            Row() {
              Text('可用 ' + formatBytes(this.partition === null ? 0 : this.partition.freeBytes))
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
              Blank()
              Text('总计 ' + formatBytes(this.partition === null ? 0 : this.partition.totalBytes))
                .fontSize(12)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .width('100%')

            Text('该数值通过 statvfs 获取数据分区可用容量，不代表整机所有存储，也不是本应用的存储限额。')
              .fontSize(11)
              .fontColor(COLOR_TEXT_TERTIARY)
              .lineHeight(17)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(20)
          .shadow({ radius: 14, color: CARD_SHADOW, offsetX: 0, offsetY: 5 })
        }

        Column({ space: 10 }) {
          SectionHeader({
            title: '文件分类',
            actionLabel: '全部文件',
            onAction: () => {
              const root = AppServices.getRoots()[0];
              AppStorage.setOrCreate(KEY_BROWSER_ROOT, root.path);
              AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, root.name);
              AppStorage.setOrCreate(KEY_BROWSER_PATH, root.path);
              this.onNavigate(TAB_FILES);
            }
          })
          if (this.analysis.categories.length > 0) {
            GridRow({
              columns: 6,
              gutter: 10,
              breakpoints: { value: ['600vp', '1000vp'], reference: BreakpointsReference.WindowSize }
            }) {
              ForEach(this.analysis.categories, (usage: CategoryUsage) => {
                GridCol({ span: { xs: 2, sm: 2, md: 1 } }) {
                  this.CategoryCard(usage)
                }
              }, (usage: CategoryUsage) => usage.category)
            }
            .width('100%')
          }
        }
        .width('100%')

        Column({ space: 10 }) {
          SectionHeader({
            title: '最近访问',
            actionLabel: this.recents.length > 0 ? '全部' : '',
            onAction: () => {
              this.openRecents();
            }
          })
          if (this.recents.length > 0) {
            Column({ space: 8 }) {
              ForEach(this.recents, (recent: RecentFile) => {
                FileRow({
                  item: recentToMetadata(recent),
                  subtitle: formatRelativeTime(recent.openedAt, Date.now()) + ' · ' + formatBytes(recent.size),
                  showMore: false,
                  onOpen: (item: FileMetadata) => {
                    openPreviewPage(item.path);
                  }
                })
              }, (recent: RecentFile) => recent.path)
            }
            .width('100%')
          } else {
            EmptyState({
              compact: true,
              icon: $r('app.media.ic_clock'),
              title: '还没有访问记录',
              hint: '打开任意文件后，这里会留下最近访问。',
              actionLabel: '去浏览文件',
              onAction: () => {
                this.goFiles();
              }
            })
          }
        }
        .width('100%')

        Row({ space: 6 }) {
          Image($r('app.media.ic_shield'))
            .width(14)
            .height(14)
            .opacity(0.55)
          Text('本地处理 · 不上传文件 · 只访问应用空间与授权目录')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 4, bottom: 8 })
      }
      .width('100%')
      .padding({
        left: this.paddingHorizontal(),
        right: this.paddingHorizontal(),
        top: 16,
        bottom: 26
      })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
