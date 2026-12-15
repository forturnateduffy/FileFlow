import { FileMetadata } from '../core/CoreTypes';
import { formatBytes, formatDateTime } from '../core/PathTools';
import {
  CARD_SHADOW,
  COLOR_CARD,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  categoryIcon,
  itemTintColor
} from '../common/UiConstants';

@Component
export struct FileIconBadge {
  @Prop item: FileMetadata;
  @Prop badgeSize: number = 44;
  @Prop iconSize: number = 23;

  build() {
    Stack() {
      Image(this.item.isDirectory ? $r('app.media.ic_folder') : categoryIcon(this.item.category))
        .width(this.iconSize)
        .height(this.iconSize)
    }
    .width(this.badgeSize)
    .height(this.badgeSize)
    .borderRadius(this.badgeSize * 0.32)
    .backgroundColor(this.item.isDirectory ? '#FFF5E2' : itemTintColor(this.item))
  }
}

@Component
export struct FileRow {
  @Prop item: FileMetadata;
  subtitle: string = '';
  @Prop favorite: boolean = false;
  @Prop showMore: boolean = true;
  @Prop showFavorite: boolean = false;
  onOpen: (item: FileMetadata) => void = () => {
  };
  onMore: (item: FileMetadata) => void = () => {
  };

  build() {
    Row() {
      Row({ space: 12 }) {
        FileIconBadge({ item: this.item })
        Column({ space: 4 }) {
          Text(this.item.name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.subtitle.length > 0 ? this.subtitle : this.defaultSubtitle())
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .onClick(() => {
        this.onOpen(this.item);
      })

      if (this.showFavorite && this.favorite) {
        Image($r('app.media.ic_star_filled'))
          .width(18)
          .height(18)
          .margin({ left: 4 })
      }
      if (this.showMore) {
        Stack() {
          Image($r('app.media.ic_more_h'))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .onClick(() => {
          this.onMore(this.item);
        })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 8, top: 10, bottom: 10 })
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  defaultSubtitle(): string {
    if (this.item.isDirectory) {
      return '文件夹';
    }
    return formatBytes(this.item.size) + ' · ' + formatDateTime(this.item.mtime);
  }
}

@Component
export struct FileGridItem {
  @Prop item: FileMetadata;
  @Prop favorite: boolean = false;
  @Prop showMore: boolean = true;
  onOpen: (item: FileMetadata) => void = () => {
  };
  onMore: (item: FileMetadata) => void = () => {
  };

  build() {
    Column({ space: 10 }) {
      Row() {
        FileIconBadge({ item: this.item, badgeSize: 48, iconSize: 25 })
        Blank()
        if (this.favorite) {
          Image($r('app.media.ic_star_filled'))
            .width(17)
            .height(17)
            .margin({ right: 4 })
        }
        if (this.showMore) {
          Stack() {
            Image($r('app.media.ic_more_h'))
              .width(18)
              .height(18)
          }
          .width(32)
          .height(32)
          .borderRadius(16)
          .onClick(() => {
            this.onMore(this.item);
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Column({ space: 4 }) {
        Text(this.item.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .lineHeight(19)
        Text(this.item.isDirectory ? '文件夹' :
          (formatBytes(this.item.size) + ' · ' + formatDateTime(this.item.mtime).substring(5, 10)))
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.onOpen(this.item);
      })
    }
    .width('100%')
    .height(158)
    .padding(12)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(COLOR_CARD)
    .borderRadius(18)
    .shadow({ radius: 12, color: CARD_SHADOW, offsetX: 0, offsetY: 4 })
  }
}
