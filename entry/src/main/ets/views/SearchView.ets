import {
  FileCategory,
  FileMetadata
} from '../core/CoreTypes';
import {
  dirname,
  formatBytes,
  relativeToRoot
} from '../core/PathTools';
import { EmptyState } from '../components/CommonComponents';
import { FileRow } from '../components/FileItems';
import {
  COLOR_BG,
  COLOR_BORDER,
  COLOR_CARD,
  COLOR_PRIMARY,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  CARD_SHADOW,
  openPreviewPage,
  readableError,
  toastMessage
} from '../common/UiConstants';
import {
  KEY_BROWSER_PATH,
  KEY_BROWSER_ROOT,
  KEY_BROWSER_ROOT_NAME,
  KEY_SEARCH_CATEGORY,
  KEY_SEARCH_KEYWORD,
  TAB_FILES
} from '../common/AppKeys';
import { AppServices } from '../services/AppServices';
import { SearchService } from '../services/SearchService';

function parseCategory(value: string | undefined): FileCategory | null {
  switch (value) {
    case FileCategory.IMAGE:
      return FileCategory.IMAGE;
    case FileCategory.VIDEO:
      return FileCategory.VIDEO;
    case FileCategory.AUDIO:
      return FileCategory.AUDIO;
    case FileCategory.DOCUMENT:
      return FileCategory.DOCUMENT;
    case FileCategory.ARCHIVE:
      return FileCategory.ARCHIVE;
    case FileCategory.OTHER:
      return FileCategory.OTHER;
    default:
      return null;
  }
}

@Component
export struct SearchView {
  onNavigate: (tab: number) => void = () => {
  };
  @StorageProp('windowWidth') windowWidth: number = 360;
  @StorageProp('dataRevision') @Watch('onDataRevision') dataRevision: number = 0;
  @State keyword: string = '';
  @State category: FileCategory | null = null;
  @State results: FileMetadata[] = [];
  @State hasSearched: boolean = false;
  @State scanned: number = 0;
  @State truncated: boolean = false;
  @State skippedCount: number = 0;
  @State errorText: string = '';
  private searchTimer: number = -1;

  aboutToAppear(): void {
    const savedKeyword = AppStorage.get<string>(KEY_SEARCH_KEYWORD);
    const savedCategory = AppStorage.get<string>(KEY_SEARCH_CATEGORY);
    this.keyword = savedKeyword === undefined ? '' : savedKeyword;
    this.category = parseCategory(savedCategory);
    if (this.keyword.trim().length > 0 || this.category !== null) {
      this.runSearch();
    }
  }

  aboutToDisappear(): void {
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  onDataRevision(): void {
    if (this.keyword.trim().length > 0 || this.category !== null) {
      this.runSearch();
    }
  }

  private horizontalPadding(): number {
    return this.windowWidth >= 720 ? 24 : 16;
  }

  private scheduleSearch(): void {
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
    }
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.runSearch();
    }, 180);
  }

  private runSearch(): void {
    if (this.keyword.trim().length === 0 && this.category === null) {
      this.results = [];
      this.hasSearched = false;
      this.scanned = 0;
      this.truncated = false;
      this.skippedCount = 0;
      this.errorText = '';
      return;
    }
    try {
      const outcome = SearchService.search(this.keyword, this.category, 200);
      this.results = outcome.items;
      this.hasSearched = true;
      this.scanned = outcome.scanned;
      this.truncated = outcome.truncated;
      this.skippedCount = outcome.skippedRoots.length + outcome.skippedCount;
      this.errorText = '';
    } catch (error) {
      this.results = [];
      this.hasSearched = true;
      this.errorText = readableError(error as Error);
    }
  }

  private onKeywordChange(value: string): void {
    this.keyword = value;
    AppStorage.setOrCreate(KEY_SEARCH_KEYWORD, value);
    this.scheduleSearch();
  }

  private clearKeyword(): void {
    this.keyword = '';
    AppStorage.setOrCreate(KEY_SEARCH_KEYWORD, '');
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
    this.runSearch();
  }

  private selectCategory(category: FileCategory | null): void {
    this.category = category;
    AppStorage.setOrCreate(KEY_SEARCH_CATEGORY, category === null ? '' : category);
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
    this.runSearch();
  }

  private clearAll(): void {
    this.keyword = '';
    this.category = null;
    AppStorage.setOrCreate(KEY_SEARCH_KEYWORD, '');
    AppStorage.setOrCreate(KEY_SEARCH_CATEGORY, '');
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
    this.runSearch();
  }

  private resultSummary(): string {
    let summary = '找到 ' + this.results.length.toString() + ' 个结果 · 扫描 ' +
      this.scanned.toString() + ' 项';
    if (this.truncated) {
      summary += ' · 结果较多，仅显示前 200 个';
    }
    if (this.skippedCount > 0) {
      summary += ' · ' + this.skippedCount.toString() + ' 处暂时无法访问';
    }
    return summary;
  }

  private locationLabel(item: FileMetadata): string {
    const root = AppServices.findRootForPath(item.path);
    if (root === null) {
      return '';
    }
    const parent = dirname(item.path);
    const relative = relativeToRoot(root.path, parent);
    if (relative === null || relative.length === 0) {
      return root.name;
    }
    return root.name + ' / ' + relative;
  }

  private subtitleFor(item: FileMetadata): string {
    const location = this.locationLabel(item);
    const prefix = item.isDirectory ? '文件夹' : formatBytes(item.size);
    return location.length > 0 ? prefix + ' · ' + location : prefix;
  }

  private openResult(item: FileMetadata): void {
    if (!item.isDirectory) {
      openPreviewPage(item.path);
      return;
    }
    const root = AppServices.findRootForPath(item.path);
    if (root === null) {
      toastMessage('该位置不在允许访问的范围内');
      return;
    }
    AppStorage.setOrCreate(KEY_BROWSER_ROOT, root.path);
    AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, root.name);
    AppStorage.setOrCreate(KEY_BROWSER_PATH, item.path);
    this.onNavigate(TAB_FILES);
  }

  @Builder
  CategoryChip(label: string, category: FileCategory | null) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.category === category ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.category === category ? Color.White : COLOR_TEXT_SECONDARY)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(this.category === category ? COLOR_PRIMARY : COLOR_CARD)
      .borderRadius(18)
      .border({
        width: 1,
        color: this.category === category ? COLOR_PRIMARY : COLOR_BORDER
      })
      .onClick(() => {
        this.selectCategory(category);
      })
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Text('搜索')
          .fontSize(27)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
        Text('按文件名实时搜索 · 范围：' + SearchService.scopeLabel())
          .fontSize(12)
          .fontColor(COLOR_TEXT_SECONDARY)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({
        left: this.horizontalPadding(),
        right: this.horizontalPadding(),
        top: 16
      })

      Row() {
        Row({ space: 8 }) {
          Image($r('app.media.ic_search'))
            .width(20)
            .height(20)
          TextInput({ text: this.keyword, placeholder: '输入文件名关键词' })
            .layoutWeight(1)
            .height(44)
            .fontSize(15)
            .fontColor(COLOR_TEXT)
            .placeholderColor(COLOR_TEXT_TERTIARY)
            .backgroundColor(Color.Transparent)
            .padding(0)
            .onChange((value: string) => {
              this.onKeywordChange(value);
            })
            .onSubmit(() => {
              this.scheduleSearch();
            })
          if (this.keyword.length > 0) {
            Stack() {
              Image($r('app.media.ic_close'))
                .width(16)
                .height(16)
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .onClick(() => {
              this.clearKeyword();
            })
          }
        }
        .width('100%')
        .padding({ left: 14, right: 8, top: 6, bottom: 6 })
        .backgroundColor(COLOR_CARD)
        .borderRadius(18)
        .shadow({ radius: 14, color: CARD_SHADOW, offsetX: 0, offsetY: 5 })
      }
      .width('100%')
      .padding({
        left: this.horizontalPadding(),
        right: this.horizontalPadding(),
        top: 14
      })

      Scroll() {
        Row({ space: 8 }) {
          this.CategoryChip('全部', null)
          this.CategoryChip('图片', FileCategory.IMAGE)
          this.CategoryChip('视频', FileCategory.VIDEO)
          this.CategoryChip('音频', FileCategory.AUDIO)
          this.CategoryChip('文档', FileCategory.DOCUMENT)
          this.CategoryChip('压缩包', FileCategory.ARCHIVE)
          this.CategoryChip('其他', FileCategory.OTHER)
        }
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(46)
      .margin({ top: 12 })

      if (this.hasSearched) {
        Row({ space: 6 }) {
          Image($r('app.media.ic_shield'))
            .width(14)
            .height(14)
            .opacity(0.55)
          Text(this.resultSummary())
            .fontSize(12)
            .fontColor(COLOR_TEXT_SECONDARY)
            .maxLines(2)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({
          left: this.horizontalPadding(),
          right: this.horizontalPadding(),
          top: 6,
          bottom: 6
        })
        .alignItems(VerticalAlign.Top)
      }

      if (this.errorText.length > 0) {
        Column() {
          EmptyState({
            compact: true,
            icon: $r('app.media.ic_info'),
            title: '搜索暂时不可用',
            hint: this.errorText + '，请检查授权目录后重试。',
            actionLabel: '重试',
            onAction: () => {
              this.runSearch();
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      } else if (!this.hasSearched) {
        Column() {
          EmptyState({
            icon: $r('app.media.ic_search'),
            title: '寻找文件，从这里开始',
            hint: '输入文件名关键词，或选择上方分类。结果会在本地实时更新，不会上传文件。'
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      } else if (this.results.length === 0) {
        Column() {
          EmptyState({
            icon: $r('app.media.ic_search'),
            title: '没有找到匹配文件',
            hint: '试试更短的关键词、切换文件类型，或检查搜索范围。',
            actionLabel: '清除搜索条件',
            onAction: () => {
              this.clearAll();
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      } else {
        List({ space: 8 }) {
          ForEach(this.results, (item: FileMetadata) => {
            ListItem() {
              FileRow({
                item: item,
                subtitle: this.subtitleFor(item),
                showMore: false,
                onOpen: (selected: FileMetadata) => {
                  this.openResult(selected);
                }
              })
            }
          }, (item: FileMetadata) => item.path)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({
          left: this.horizontalPadding(),
          right: this.horizontalPadding(),
          top: 4,
          bottom: 24
        })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
  }
}
