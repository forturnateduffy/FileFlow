import router from '@ohos.router';
import {
  FileCategory,
  FileMetadata
} from '../core/CoreTypes';
import { categoryLabel } from '../core/CoreTypes';
import {
  dirname,
  extensionOf,
  formatBytes,
  formatDateTime,
  isTextPreviewable,
  relativeToRoot
} from '../core/PathTools';
import { FileIconBadge } from '../components/FileItems';
import {
  CARD_SHADOW,
  COLOR_BG,
  COLOR_BORDER,
  COLOR_CARD,
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_PRIMARY_LIGHT,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_WARNING,
  readableError,
  toastMessage
} from '../common/UiConstants';
import { AppServices } from '../services/AppServices';
import { KEY_DATA_REVISION } from '../common/AppKeys';
import { FileManagerService } from '../services/FileManagerService';
import { PreferencesService } from '../services/PreferencesService';
import { ShareService } from '../services/ShareService';

const TEXT_PREVIEW_BYTES = 200000;
const TEXT_PREVIEW_CHARS = 8000;

@Entry
@Component
struct PreviewPage {
  @StorageProp('previewPath') previewPath: string = '';
  @State meta: FileMetadata | null = null;
  @State favorite: boolean = false;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State previewText: string = '';
  @State textTruncated: boolean = false;
  @State imageFailed: boolean = false;
  @State supportingText: string = '';

  aboutToAppear(): void {
    this.loadFile();
  }

  private loadFile(): void {
    this.loading = true;
    this.errorText = '';
    this.previewText = '';
    this.textTruncated = false;
    this.imageFailed = false;
    this.supportingText = '';
    if (this.previewPath.length === 0) {
      this.errorText = '没有选择要预览的文件';
      this.loading = false;
      return;
    }
    try {
      const file = FileManagerService.describe(this.previewPath);
      if (file.isDirectory) {
        this.errorText = '预览页面只支持文件，请在文件页打开文件夹';
        this.loading = false;
        return;
      }
      this.meta = file;
      this.favorite = PreferencesService.isFavorite(file.path);
      FileManagerService.recordAccess(file);
      if (file.size > TEXT_PREVIEW_BYTES && isTextPreviewable(file.name)) {
        this.supportingText = '文件超过 200 KB，暂不在应用内展开全文，可分享给其他应用查看。';
      } else if (isTextPreviewable(file.name)) {
        try {
          const content = FileManagerService.readText(file.path);
          if (content.length > TEXT_PREVIEW_CHARS) {
            this.previewText = content.substring(0, TEXT_PREVIEW_CHARS);
            this.textTruncated = true;
          } else {
            this.previewText = content;
          }
        } catch (error) {
          this.supportingText = '文本读取失败：' + readableError(error as Error);
        }
      } else if (file.category !== FileCategory.IMAGE) {
        this.supportingText = '此文件类型暂不支持应用内预览，可以通过分享交给其他应用打开。';
      }
    } catch (error) {
      this.errorText = readableError(error as Error);
    }
    this.loading = false;
  }

  private locationLabel(): string {
    if (this.meta === null) {
      return '';
    }
    const root = AppServices.findRootForPath(this.meta.path);
    if (root === null) {
      return '';
    }
    const parent = dirname(this.meta.path);
    const relative = relativeToRoot(root.path, parent);
    if (relative === null || relative.length === 0) {
      return root.name;
    }
    return root.name + ' / ' + relative;
  }

  private typeText(): string {
    if (this.meta === null) {
      return '';
    }
    const ext = extensionOf(this.meta.name);
    const extLabel = ext.length > 0 ? ext.toUpperCase() : '无扩展名';
    return categoryLabel(this.meta.category) + ' · ' + extLabel;
  }

  private toggleFavorite(): void {
    if (this.meta === null) {
      return;
    }
    try {
      const next = FileManagerService.toggleFavorite(this.meta);
      this.favorite = next;
      toastMessage(next ? '已收藏「' + this.meta.name + '」' : '已取消收藏');
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private async shareCurrent(): Promise<void> {
    if (this.meta === null) {
      return;
    }
    try {
      await ShareService.share(this.meta);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private deleteCurrent(): void {
    if (this.meta === null) {
      return;
    }
    try {
      const name = this.meta.name;
      FileManagerService.delete(this.meta.path);
      toastMessage('已删除「' + name + '」');
      const current = AppStorage.get<number>(KEY_DATA_REVISION);
      AppStorage.setOrCreate(KEY_DATA_REVISION, (current === undefined ? 0 : current) + 1);
      router.back();
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private confirmDelete(): void {
    if (this.meta === null) {
      return;
    }
    AlertDialog.show({
      title: '删除文件',
      message: '将删除文件「' + this.meta.name + '」，删除后不可恢复。',
      autoCancel: true,
      primaryButton: {
        value: '删除',
        action: () => {
          this.deleteCurrent();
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
  InfoRow(label: string, value: string) {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(13)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width(70)
      Text(value)
        .fontSize(13)
        .fontColor(COLOR_TEXT)
        .lineHeight(19)
        .layoutWeight(1)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  ActionButton(icon: Resource, label: string, tint: string, labelColor: string, action: () => void) {
    Column({ space: 4 }) {
      Image(icon)
        .width(21)
        .height(21)
      Text(label)
        .fontSize(11)
        .fontColor(labelColor)
        .fontWeight(FontWeight.Medium)
    }
    .layoutWeight(1)
    .height(54)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(tint)
    .onClick(action)
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Stack() {
          Image($r('app.media.ic_back'))
            .width(20)
            .height(20)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(COLOR_CARD)
        .shadow({ radius: 10, color: CARD_SHADOW, offsetX: 0, offsetY: 3 })
        .onClick(() => {
          router.back();
        })

        Text('文件预览')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      if (this.loading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(COLOR_PRIMARY)
          Text('正在读取文件…')
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.errorText.length > 0 || this.meta === null) {
        Column({ space: 12 }) {
          Stack() {
            Image($r('app.media.ic_info'))
              .width(32)
              .height(32)
          }
          .width(70)
          .height(70)
          .borderRadius(22)
          .backgroundColor('#FFF1F1')
          Text('无法预览这个文件')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
          Text(this.errorText.length > 0 ? this.errorText : '文件可能已被移动或删除')
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
            .textAlign(TextAlign.Center)
            .lineHeight(20)
            .constraintSize({ maxWidth: 320 })
          Button('返回')
            .height(40)
            .fontSize(14)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_PRIMARY_LIGHT)
            .type(ButtonType.Capsule)
            .onClick(() => {
              router.back();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 24, right: 24 })
      } else {
        Scroll() {
          Column({ space: 14 }) {
            Column({ space: 10 }) {
              if (this.meta.category === FileCategory.IMAGE && !this.imageFailed) {
                Image(AppServices.toFileUri(this.meta.path))
                  .width('100%')
                  .height(240)
                  .objectFit(ImageFit.Contain)
                  .borderRadius(16)
                  .backgroundColor('#EEF3FA')
                  .onError(() => {
                    this.imageFailed = true;
                    this.supportingText = '图片预览失败，可通过分享交给其他应用打开。';
                  })
              } else {
                Column({ space: 12 }) {
                  FileIconBadge({ item: this.meta, badgeSize: 88, iconSize: 46 })
                  Text(this.meta.name)
                    .fontSize(18)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_TEXT)
                    .textAlign(TextAlign.Center)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.supportingText.length > 0 ? this.supportingText :
                    '此文件类型暂不支持应用内预览，可以通过分享交给其他应用打开。')
                    .fontSize(12)
                    .fontColor(COLOR_TEXT_SECONDARY)
                    .textAlign(TextAlign.Center)
                    .lineHeight(19)
                    .constraintSize({ maxWidth: 300 })
                }
                .width('100%')
                .padding({ top: 22, bottom: 22 })
                .alignItems(HorizontalAlign.Center)
              }
              if (this.previewText.length > 0) {
                Column({ space: 8 }) {
                  Row({ space: 6 }) {
                    Image($r('app.media.ic_document'))
                      .width(16)
                      .height(16)
                    Text('文本预览')
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                    Blank()
                    if (this.textTruncated) {
                      Text('仅显示前 8000 字符')
                        .fontSize(11)
                        .fontColor(COLOR_TEXT_TERTIARY)
                    }
                  }
                  .width('100%')
                  Text(this.previewText)
                    .fontSize(13)
                    .fontColor(COLOR_TEXT)
                    .lineHeight(21)
                    .width('100%')
                }
                .width('100%')
                .padding(14)
                .backgroundColor('#F9FBFF')
                .borderRadius(16)
                .border({ width: 1, color: '#E8F0FA' })
                .alignItems(HorizontalAlign.Start)
              } else if (this.supportingText.length > 0) {
                Text(this.supportingText)
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_SECONDARY)
                  .lineHeight(19)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding({ top: 2, bottom: 4 })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(22)
            .shadow({ radius: 16, color: CARD_SHADOW, offsetX: 0, offsetY: 6 })
            .alignItems(HorizontalAlign.Center)

            Column({ space: 13 }) {
              Text('文件信息')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
                .width('100%')
              this.InfoRow('名称', this.meta.name)
              this.InfoRow('类型', this.typeText())
              this.InfoRow('大小', formatBytes(this.meta.size))
              this.InfoRow('修改时间', formatDateTime(this.meta.mtime))
              this.InfoRow('位置', this.locationLabel())
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(20)
            .shadow({ radius: 14, color: CARD_SHADOW, offsetX: 0, offsetY: 5 })
            .alignItems(HorizontalAlign.Start)

            Row({ space: 6 }) {
              Image($r('app.media.ic_shield'))
                .width(14)
                .height(14)
                .opacity(0.55)
              Text('打开此文件会记录到“最近访问”，记录仅保存在本机')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 2, bottom: 6 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 18 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }

      if (this.meta !== null && this.errorText.length === 0) {
        Row({ space: 8 }) {
          this.ActionButton(
            this.favorite ? $r('app.media.ic_star_filled') : $r('app.media.ic_star'),
            this.favorite ? '已收藏' : '收藏',
            this.favorite ? '#FFF7E6' : COLOR_PRIMARY_LIGHT,
            this.favorite ? COLOR_WARNING : COLOR_PRIMARY,
            () => {
              this.toggleFavorite();
            }
          )
          this.ActionButton(
            $r('app.media.ic_share'),
            '分享',
            COLOR_PRIMARY_LIGHT,
            COLOR_PRIMARY,
            () => {
              this.shareCurrent();
            }
          )
          this.ActionButton(
            $r('app.media.ic_trash'),
            '删除',
            '#FFF1F1',
            COLOR_DANGER,
            () => {
              this.confirmDelete();
            }
          )
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })
        .backgroundColor(COLOR_CARD)
        .border({ width: { top: 1 }, color: COLOR_BORDER })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
  }
}
