import {
  CommonFolder,
  FavoriteFile,
  FileCategory,
  FileMetadata,
  Recommendation,
  RecommendationAction,
  RecentFile
} from '../core/CoreTypes';
import { categoryLabel } from '../core/CoreTypes';
import {
  formatBytes,
  formatRelativeTime,
  relativeToRoot
} from '../core/PathTools';
import { EmptyState, SectionHeader } from '../components/CommonComponents';
import { FileIconBadge, FileRow } from '../components/FileItems';
import {
  CARD_SHADOW,
  COLOR_BG,
  COLOR_CARD,
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_PRIMARY_LIGHT,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  openPreviewPage,
  readableError,
  toastMessage
} from '../common/UiConstants';
import {
  KEY_ASSISTANT_SECTION,
  KEY_BROWSER_PATH,
  KEY_BROWSER_ROOT,
  KEY_BROWSER_ROOT_NAME,
  KEY_SEARCH_CATEGORY,
  KEY_SEARCH_KEYWORD,
  TAB_ANALYSIS,
  TAB_FILES,
  TAB_SEARCH
} from '../common/AppKeys';
import { AppServices } from '../services/AppServices';
import { AssistantService, AssistantSnapshot } from '../services/AssistantService';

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

function favoriteToMetadata(favorite: FavoriteFile): FileMetadata {
  return {
    path: favorite.path,
    name: favorite.name,
    isDirectory: false,
    size: favorite.size,
    mtime: favorite.addedAt,
    category: favorite.category
  };
}

function folderToMetadata(folder: CommonFolder): FileMetadata {
  return {
    path: folder.path,
    name: folder.name,
    isDirectory: true,
    size: 0,
    mtime: folder.lastVisitedAt,
    category: FileCategory.OTHER
  };
}

@Component
export struct AssistantView {
  onNavigate: (tab: number) => void = () => {
  };
  @StorageProp('windowWidth') windowWidth: number = 360;
  @StorageProp('dataRevision') @Watch('onDataRevision') dataRevision: number = 0;
  @State recents: RecentFile[] = [];
  @State favorites: FavoriteFile[] = [];
  @State commonFolders: CommonFolder[] = [];
  @State recommendations: Recommendation[] = [];
  @State rootFileCount: number = 0;
  @State section: number = 0;
  @State errorText: string = '';

  aboutToAppear(): void {
    const savedSection = AppStorage.get<number>(KEY_ASSISTANT_SECTION);
    if (savedSection !== undefined && savedSection >= 0 && savedSection <= 3) {
      this.section = savedSection;
    }
    this.loadData();
  }

  onDataRevision(): void {
    this.loadData();
  }

  private loadData(): void {
    try {
      const snapshot: AssistantSnapshot = AssistantService.getSnapshot();
      this.recents = snapshot.recent;
      this.favorites = snapshot.favorites;
      this.commonFolders = snapshot.commonFolders;
      this.recommendations = snapshot.recommendations;
      this.rootFileCount = snapshot.rootFileCount;
      this.errorText = '';
    } catch (error) {
      this.errorText = readableError(error as Error);
    }
  }

  private horizontalPadding(): number {
    return this.windowWidth >= 720 ? 24 : 16;
  }

  private selectSection(index: number): void {
    this.section = index;
    AppStorage.setOrCreate(KEY_ASSISTANT_SECTION, index);
  }

  private locationLabel(path: string): string {
    const root = AppServices.findRootForPath(path);
    if (root === null) {
      return '';
    }
    const relative = relativeToRoot(root.path, path);
    if (relative === null || relative.length === 0) {
      return root.name;
    }
    return root.name + ' / ' + relative;
  }

  private folderLocation(folder: CommonFolder): string {
    const root = AppServices.findRootForPath(folder.path);
    if (root === null) {
      return '';
    }
    const relative = relativeToRoot(root.path, folder.path);
    if (relative === null || relative.length === 0) {
      return root.name;
    }
    return root.name + ' / ' + relative;
  }

  private openFolder(folder: CommonFolder): void {
    const root = AppServices.findRootForPath(folder.path);
    if (root === null) {
      toastMessage('该文件夹已不可访问，请重新授权');
      return;
    }
    AppStorage.setOrCreate(KEY_BROWSER_ROOT, root.path);
    AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, root.name);
    AppStorage.setOrCreate(KEY_BROWSER_PATH, folder.path);
    this.onNavigate(TAB_FILES);
  }

  private doClearRecents(): void {
    AssistantService.clearRecents();
    toastMessage('已清空最近访问记录');
    this.loadData();
  }

  private confirmClearRecents(): void {
    AlertDialog.show({
      title: '清空最近访问',
      message: '将清空最近访问记录，不会删除文件本身，也不会影响收藏。',
      autoCancel: true,
      primaryButton: {
        value: '清空',
        action: () => {
          this.doClearRecents();
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  private removeFavorite(favorite: FavoriteFile): void {
    AssistantService.removeFavorite(favorite.path);
    toastMessage('已取消收藏「' + favorite.name + '」');
    this.loadData();
  }

  private recommendationIcon(type: RecommendationAction): Resource {
    if (type === RecommendationAction.OPEN_SEARCH) {
      return $r('app.media.ic_search');
    }
    if (type === RecommendationAction.OPEN_ANALYSIS) {
      return $r('app.media.ic_analysis');
    }
    if (type === RecommendationAction.OPEN_FILES) {
      return $r('app.media.ic_files');
    }
    if (type === RecommendationAction.OPEN_FAVORITES) {
      return $r('app.media.ic_star_filled');
    }
    if (type === RecommendationAction.ORGANIZE_ROOT) {
      return $r('app.media.ic_folder_plus');
    }
    return $r('app.media.ic_assistant');
  }

  private recommendationTint(type: RecommendationAction): string {
    if (type === RecommendationAction.OPEN_ANALYSIS) {
      return '#E8FBF2';
    }
    if (type === RecommendationAction.ORGANIZE_ROOT) {
      return '#FFF5E2';
    }
    if (type === RecommendationAction.OPEN_FAVORITES) {
      return '#FFF7E6';
    }
    if (type === RecommendationAction.OPEN_FILES) {
      return '#EAF3FF';
    }
    return '#EEF5FF';
  }

  private hasOrganizeRecommendation(): boolean {
    for (let i = 0; i < this.recommendations.length; i++) {
      if (this.recommendations[i].actionType === RecommendationAction.ORGANIZE_ROOT) {
        return true;
      }
    }
    return false;
  }

  private handleRecommendation(recommendation: Recommendation): void {
    if (recommendation.actionType === RecommendationAction.OPEN_SEARCH) {
      AppStorage.setOrCreate(KEY_SEARCH_KEYWORD, '');
      AppStorage.setOrCreate(KEY_SEARCH_CATEGORY, recommendation.target);
      this.onNavigate(TAB_SEARCH);
      return;
    }
    if (recommendation.actionType === RecommendationAction.OPEN_FILES) {
      const root = AppServices.getRoots()[0];
      AppStorage.setOrCreate(KEY_BROWSER_ROOT, root.path);
      AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, root.name);
      AppStorage.setOrCreate(KEY_BROWSER_PATH, recommendation.target.length > 0 ? recommendation.target : root.path);
      this.onNavigate(TAB_FILES);
      return;
    }
    if (recommendation.actionType === RecommendationAction.OPEN_ANALYSIS) {
      this.onNavigate(TAB_ANALYSIS);
      return;
    }
    if (recommendation.actionType === RecommendationAction.OPEN_FAVORITES) {
      this.selectSection(1);
      return;
    }
    if (recommendation.actionType === RecommendationAction.ORGANIZE_ROOT) {
      this.confirmOrganize();
    }
  }

  private doOrganize(): void {
    try {
      const result = AssistantService.organizeRoot();
      if (result.moves.length === 0) {
        toastMessage('根目录没有可整理的文件');
      } else {
        toastMessage('已整理 ' + result.moves.length.toString() + ' 个文件，新建 ' +
          result.createdFolders.length.toString() + ' 个分类文件夹');
      }
      this.loadData();
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private confirmOrganize(): void {
    if (this.rootFileCount === 0) {
      toastMessage('根目录暂无可整理文件，先把文件移动或保存到“应用空间”根目录');
      return;
    }
    AlertDialog.show({
      title: '智能整理根目录',
      message: '将把“应用空间”根目录下的文件按类型移入 图片 / 视频 / 音频 / 文档 / 压缩包 / 其他 文件夹。\n\n重名文件会自动编号，子文件夹不会被改动。整理完成后可在“文件”页继续手动调整。',
      autoCancel: true,
      primaryButton: {
        value: '开始整理',
        action: () => {
          this.doOrganize();
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  @Builder
  SectionChip(label: string, count: number, index: number) {
    Row({ space: 5 }) {
      Text(label)
        .fontSize(13)
        .fontWeight(this.section === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.section === index ? Color.White : COLOR_TEXT_SECONDARY)
      Text(count.toString())
        .fontSize(11)
        .fontColor(this.section === index ? '#D9FFFFFF' : COLOR_TEXT_TERTIARY)
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .backgroundColor(this.section === index ? '#33FFFFFF' : '#EEF3FA')
        .borderRadius(8)
    }
    .padding({ left: 13, right: 11, top: 9, bottom: 9 })
    .backgroundColor(this.section === index ? COLOR_PRIMARY : COLOR_CARD)
    .borderRadius(18)
    .border({ width: 1, color: this.section === index ? COLOR_PRIMARY : '#E2EAF6' })
    .onClick(() => {
      this.selectSection(index);
    })
  }

  @Builder
  FavoriteRow(favorite: FavoriteFile) {
    Row({ space: 10 }) {
      Row({ space: 12 }) {
        FileIconBadge({ item: favoriteToMetadata(favorite), badgeSize: 44 })
        Column({ space: 3 }) {
          Text(favorite.name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(formatBytes(favorite.size) + ' · ' + categoryLabel(favorite.category) + ' · 收藏于 ' +
            formatRelativeTime(favorite.addedAt, Date.now()))
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .onClick(() => {
        openPreviewPage(favorite.path);
      })

      Stack() {
        Image($r('app.media.ic_star_filled'))
          .width(20)
          .height(20)
      }
      .width(38)
      .height(38)
      .borderRadius(19)
      .backgroundColor('#FFF7E6')
      .onClick(() => {
        this.removeFavorite(favorite);
      })
    }
    .width('100%')
    .padding({ left: 10, right: 8, top: 9, bottom: 9 })
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SuggestionCard(recommendation: Recommendation) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Stack() {
          Image(this.recommendationIcon(recommendation.actionType))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(this.recommendationTint(recommendation.actionType))

        Text(recommendation.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .lineHeight(21)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(recommendation.detail)
        .fontSize(12)
        .fontColor(COLOR_TEXT_SECONDARY)
        .lineHeight(19)
        .width('100%')

      Button(recommendation.actionLabel)
        .height(34)
        .fontSize(13)
        .fontColor(recommendation.actionType === RecommendationAction.ORGANIZE_ROOT ? Color.White : COLOR_PRIMARY)
        .backgroundColor(recommendation.actionType === RecommendationAction.ORGANIZE_ROOT ? COLOR_PRIMARY : COLOR_PRIMARY_LIGHT)
        .type(ButtonType.Capsule)
        .onClick(() => {
          this.handleRecommendation(recommendation);
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(COLOR_CARD)
    .borderRadius(18)
    .border({ width: 1, color: '#EAF0FA' })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Row({ space: 12 }) {
          Stack() {
            Image($r('app.media.ic_assistant'))
              .width(26)
              .height(26)
          }
          .width(50)
          .height(50)
          .borderRadius(16)
          .backgroundColor('#F3EDFF')

          Column({ space: 3 }) {
            Text('智能助手')
              .fontSize(27)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
            Text('本地规则驱动 · 整理建议不离开设备')
              .fontSize(12)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.errorText.length > 0) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_info'))
              .width(18)
              .height(18)
            Text(this.errorText)
              .fontSize(12)
              .fontColor(COLOR_DANGER)
              .layoutWeight(1)
            Text('重试')
              .fontSize(12)
              .fontColor(COLOR_PRIMARY)
              .onClick(() => {
                this.loadData();
              })
          }
          .width('100%')
          .padding(12)
          .borderRadius(14)
          .backgroundColor('#FFF1F1')
        }

        Scroll() {
          Row({ space: 8 }) {
            this.SectionChip('最近访问', this.recents.length, 0)
            this.SectionChip('我的收藏', this.favorites.length, 1)
            this.SectionChip('常用文件夹', this.commonFolders.length, 2)
            this.SectionChip('智能建议', this.recommendations.length, 3)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(40)

        if (this.section === 0) {
          if (this.recents.length === 0) {
            EmptyState({
              icon: $r('app.media.ic_clock'),
              title: '暂无访问记录',
              hint: '在文件页或搜索结果中打开文件后，最近访问会出现在这里。',
              actionLabel: '去浏览文件',
              onAction: () => {
                this.onNavigate(TAB_FILES);
              }
            })
          } else {
            SectionHeader({
              title: '最近打开的文件',
              actionLabel: '清空记录',
              onAction: () => {
                this.confirmClearRecents();
              }
            })
            Column({ space: 8 }) {
              ForEach(this.recents, (recent: RecentFile) => {
                FileRow({
                  item: recentToMetadata(recent),
                  subtitle: formatRelativeTime(recent.openedAt, Date.now()) + ' · ' +
                    formatBytes(recent.size) + ' · ' + categoryLabel(recent.category),
                  showMore: false,
                  onOpen: (item: FileMetadata) => {
                    openPreviewPage(item.path);
                  }
                })
              }, (recent: RecentFile) => recent.path)
            }
            .width('100%')
          }
        } else if (this.section === 1) {
          if (this.favorites.length === 0) {
            EmptyState({
              icon: $r('app.media.ic_star'),
              title: '还没有收藏文件',
              hint: '在文件页点击文件右侧的“更多”，即可把重要资料加入收藏。',
              actionLabel: '去文件页',
              onAction: () => {
                this.onNavigate(TAB_FILES);
              }
            })
          } else {
            SectionHeader({
              title: '我的收藏',
              actionLabel: '',
              onAction: () => {
              }
            })
            Column({ space: 8 }) {
              ForEach(this.favorites, (favorite: FavoriteFile) => {
                this.FavoriteRow(favorite)
              }, (favorite: FavoriteFile) => favorite.path)
            }
            .width('100%')
          }
        } else if (this.section === 2) {
          if (this.commonFolders.length === 0) {
            EmptyState({
              icon: $r('app.media.ic_folder'),
              title: '暂无常用文件夹',
              hint: '浏览过的文件夹会被记录在这里，方便快速返回。',
              actionLabel: '去浏览文件',
              onAction: () => {
                this.onNavigate(TAB_FILES);
              }
            })
          } else {
            SectionHeader({
              title: '常用文件夹',
              actionLabel: '',
              onAction: () => {
              }
            })
            Column({ space: 8 }) {
              ForEach(this.commonFolders, (folder: CommonFolder) => {
                Row({ space: 10 }) {
                  FileIconBadge({ item: folderToMetadata(folder), badgeSize: 44 })
                  Column({ space: 3 }) {
                    Text(folder.name)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text('访问 ' + folder.visits.toString() + ' 次 · 最近 ' +
                      formatRelativeTime(folder.lastVisitedAt, Date.now()) + ' · ' + this.folderLocation(folder))
                      .fontSize(11)
                      .fontColor(COLOR_TEXT_TERTIARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Image($r('app.media.ic_chevron_right'))
                    .width(15)
                    .height(15)
                    .opacity(0.45)
                }
                .width('100%')
                .padding({ left: 10, right: 10, top: 9, bottom: 9 })
                .backgroundColor(COLOR_CARD)
                .borderRadius(16)
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openFolder(folder);
                })
              }, (folder: CommonFolder) => folder.path)
            }
            .width('100%')
          }
        } else {
          SectionHeader({
            title: '智能建议',
            actionLabel: '',
            onAction: () => {
            }
          })
          Column({ space: 10 }) {
            ForEach(this.recommendations, (recommendation: Recommendation) => {
              this.SuggestionCard(recommendation)
            }, (recommendation: Recommendation) => recommendation.id)
          }
          .width('100%')

          if (!this.hasOrganizeRecommendation()) {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Stack() {
                  Image($r('app.media.ic_folder_plus'))
                    .width(20)
                    .height(20)
                }
                .width(38)
                .height(38)
                .borderRadius(12)
                .backgroundColor('#FFF5E2')

                Text('一键智能整理')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_TEXT)
                  .layoutWeight(1)
              }
              .width('100%')

              Text('把“应用空间”根目录下的文件按六类移入同名文件夹；重名自动编号，子文件夹保持不变。')
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
                .lineHeight(19)
                .width('100%')

              Button(this.rootFileCount > 0 ? '整理根目录（' + this.rootFileCount.toString() + ' 个文件）' : '根目录暂无可整理文件')
                .height(34)
                .fontSize(13)
                .fontColor(COLOR_PRIMARY)
                .backgroundColor(COLOR_PRIMARY_LIGHT)
                .type(ButtonType.Capsule)
                .enabled(this.rootFileCount > 0)
                .opacity(this.rootFileCount > 0 ? 1 : 0.45)
                .onClick(() => {
                  this.confirmOrganize();
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#F8FBFF')
            .borderRadius(18)
            .border({ width: 1, color: '#E2ECFC' })
            .alignItems(HorizontalAlign.Start)
          }

          Text('以上建议由设备本地的确定性规则生成（最近访问类型、收藏数量、大文件与过期文件统计），不调用云端模型，不会上传文件名或内容。')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .lineHeight(17)
            .width('100%')
        }

        Row({ space: 6 }) {
          Image($r('app.media.ic_shield'))
            .width(14)
            .height(14)
            .opacity(0.55)
          Text('本地保存访问足迹 · 可在“最近访问”中随时清空')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 2, bottom: 8 })
      }
      .width('100%')
      .padding({
        left: this.horizontalPadding(),
        right: this.horizontalPadding(),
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
