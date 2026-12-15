import {
  CategoryUsage,
  CleanupScan,
  FileMetadata,
  StorageAnalysis
} from '../core/CoreTypes';
import {
  dirname,
  formatBytes,
  relativeToRoot
} from '../core/PathTools';
import { SectionHeader } from '../components/CommonComponents';
import { FileRow } from '../components/FileItems';
import { CategoryBar } from '../components/CategoryBar';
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
  COLOR_WARNING,
  categoryColor,
  categoryIcon,
  categoryTint,
  openPreviewPage,
  readableError,
  toastMessage
} from '../common/UiConstants';
import { AppServices } from '../services/AppServices';
import {
  CleanupResult,
  PartitionInfo,
  StorageService
} from '../services/StorageService';

function emptyAnalysis(): StorageAnalysis {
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

function emptyCleanup(): CleanupScan {
  return {
    cacheFiles: [],
    cacheBytes: 0,
    tempFiles: [],
    tempBytes: 0,
    truncated: false,
    skippedRoots: []
  };
}

@Component
export struct AnalysisView {
  onNavigate: (tab: number) => void = () => {
  };
  @StorageProp('windowWidth') windowWidth: number = 360;
  @StorageProp('dataRevision') @Watch('onDataRevision') dataRevision: number = 0;
  @State analysis: StorageAnalysis = emptyAnalysis();
  @State cleanup: CleanupScan = emptyCleanup();
  @State partition: PartitionInfo | null = null;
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
      this.cleanup = StorageService.scanCleanup();
      this.partition = StorageService.getPartitionInfo();
      this.errorText = '';
    } catch (error) {
      this.errorText = readableError(error as Error);
    }
  }

  private horizontalPadding(): number {
    return this.windowWidth >= 720 ? 24 : 16;
  }

  private usedCategories(): CategoryUsage[] {
    const result: CategoryUsage[] = [];
    for (let i = 0; i < this.analysis.categories.length; i++) {
      if (this.analysis.categories[i].bytes > 0) {
        result.push(this.analysis.categories[i]);
      }
    }
    return result;
  }

  private largeUserFiles(): FileMetadata[] {
    const result: FileMetadata[] = [];
    for (let i = 0; i < this.analysis.largeFiles.length; i++) {
      const file = this.analysis.largeFiles[i];
      if (AppServices.findRootForPath(file.path) !== null) {
        result.push(file);
      }
      if (result.length >= 5) {
        break;
      }
    }
    return result;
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

  private scanNote(): string {
    let note = '扫描 ' + this.analysis.scanned.toString() + ' 项，最多统计 10,000 项、16 层目录';
    if (this.analysis.truncated) {
      note += '；已达到上限，结果可能不完整';
    }
    if (this.analysis.skippedRoots.length + this.analysis.skippedCount > 0) {
      note += '；部分项目无法访问';
    }
    return note;
  }

  private doCleanCache(): void {
    const result: CleanupResult = StorageService.cleanCache();
    if (result.failed > 0) {
      toastMessage(result.message + '（成功 ' + result.deleted.toString() + ' 个，失败 ' +
        result.failed.toString() + ' 个）');
    } else {
      toastMessage('已清理 ' + result.deleted.toString() + ' 个缓存文件，释放 ' +
        formatBytes(result.releasedBytes));
    }
    this.loadData();
  }

  private doCleanTemp(): void {
    const result: CleanupResult = StorageService.cleanTempFiles();
    if (result.failed > 0) {
      toastMessage(result.message + '（成功 ' + result.deleted.toString() + ' 个，失败 ' +
        result.failed.toString() + ' 个）');
    } else {
      toastMessage('已清理 ' + result.deleted.toString() + ' 个临时/备份文件，释放 ' +
        formatBytes(result.releasedBytes));
    }
    this.loadData();
  }

  private confirmCleanCache(): void {
    if (this.cleanup.cacheFiles.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '清理应用缓存',
      message: '将删除 ' + this.cleanup.cacheFiles.length.toString() + ' 个缓存文件，预计释放 ' +
        formatBytes(this.cleanup.cacheBytes) + '。\n\n只清理 cacheDir，不会删除“我的文件”中你保存的内容。',
      autoCancel: true,
      primaryButton: {
        value: '确认清理',
        action: () => {
          this.doCleanCache();
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  private confirmCleanTemp(): void {
    if (this.cleanup.tempFiles.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '清理临时与备份文件',
      message: '发现 ' + this.cleanup.tempFiles.length.toString() + ' 个扩展名为 .tmp/.bak/.log/.cache/.part 等的文件，共 ' +
        formatBytes(this.cleanup.tempBytes) + '。\n\n它们可能包含你仍需保留的日志或备份，请确认后再清理；删除后不可恢复。',
      autoCancel: true,
      primaryButton: {
        value: '确认清理',
        action: () => {
          this.doCleanTemp();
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
  Metric(value: string, label: string) {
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
  CategoryUsageRow(usage: CategoryUsage) {
    Row({ space: 10 }) {
      Row()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(categoryColor(usage.category))
      Stack() {
        Image(categoryIcon(usage.category))
          .width(18)
          .height(18)
      }
      .width(34)
      .height(34)
      .borderRadius(11)
      .backgroundColor(categoryTint(usage.category))

      Column({ space: 2 }) {
        Text(usage.label)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
        Text(usage.fileCount.toString() + ' 个文件')
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Column({ space: 2 }) {
        Text(formatBytes(usage.bytes))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
        Text(Math.round(usage.ratio * 100).toString() + '%')
          .fontSize(11)
          .fontColor(COLOR_TEXT_SECONDARY)
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 4 }) {
          Text('存储分析')
            .fontSize(27)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
          Text('看清应用空间去向，清理前由你确认')
            .fontSize(12)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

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

        Column({ space: 16 }) {
          Row({ space: 12 }) {
            Stack() {
              Image($r('app.media.ic_analysis'))
                .width(24)
                .height(24)
            }
            .width(46)
            .height(46)
            .borderRadius(15)
            .backgroundColor(Color.White)

            Column({ space: 3 }) {
              Text('应用专属空间')
                .fontSize(13)
                .fontColor('#D9FFFFFF')
              Text('仅统计本应用可访问的文件')
                .fontSize(11)
                .fontColor('#BFFFFFFF')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')

          Text(formatBytes(this.analysis.totalBytes))
            .fontSize(36)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .width('100%')
          Text('filesDir + cacheDir · 不含整机其他应用的数据')
            .fontSize(11)
            .fontColor('#CCFFFFFF')
            .width('100%')

          Row({ space: 10 }) {
            this.Metric(this.analysis.fileCount.toString(), '文件')
            this.Metric(this.analysis.directoryCount.toString(), '文件夹')
            this.Metric(this.analysis.largeFiles.length.toString(), '大文件')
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
        .alignItems(HorizontalAlign.Start)

        Row({ space: 8 }) {
          Image($r('app.media.ic_shield'))
            .width(16)
            .height(16)
            .opacity(0.7)
          Text('统计范围：本应用 filesDir + cacheDir。' + this.scanNote())
            .fontSize(11)
            .fontColor(COLOR_TEXT_SECONDARY)
            .lineHeight(17)
            .layoutWeight(1)
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#EEF5FF')
        .borderRadius(14)
        .alignItems(VerticalAlign.Top)

        if (this.analysis.truncated) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_info'))
              .width(16)
              .height(16)
            Text('文件数量达到扫描上限，当前统计可能不完整。清理后重新扫描可刷新结果。')
              .fontSize(11)
              .fontColor('#B45309')
              .lineHeight(17)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FFF7E6')
          .borderRadius(14)
          .alignItems(VerticalAlign.Top)
        }

        if (this.partition !== null) {
          Column({ space: 10 }) {
            Row() {
              Text('设备数据分区')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Blank()
              Text('系统接口 · 非应用配额')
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

            Text('该数值通过 statvfs 获取数据分区容量，不代表整机所有存储，也不是本应用的存储限额。')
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

        Column({ space: 12 }) {
          SectionHeader({ title: '类型占比' })
          CategoryBar({ data: this.analysis.categories, barHeight: 14 })
          if (this.usedCategories().length > 0) {
            Column({ space: 14 }) {
              ForEach(this.usedCategories(), (usage: CategoryUsage) => {
                this.CategoryUsageRow(usage)
              }, (usage: CategoryUsage) => usage.category)
            }
            .width('100%')
            .margin({ top: 4 })
          } else {
            Text('暂无可统计的文件，导入或新建文件后这里会显示类型占比。')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
              .lineHeight(18)
              .width('100%')
          }
        }
        .width('100%')
        .padding(18)
        .backgroundColor(COLOR_CARD)
        .borderRadius(22)
        .shadow({ radius: 16, color: CARD_SHADOW, offsetX: 0, offsetY: 6 })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 12 }) {
          SectionHeader({ title: '大文件' })
          Text('超过 ' + formatBytes(this.analysis.largeFileThreshold) + ' 的可访问文件，最多显示 5 个。点击可查看详情。')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .lineHeight(17)
            .width('100%')
          if (this.largeUserFiles().length > 0) {
            Column({ space: 8 }) {
              ForEach(this.largeUserFiles(), (file: FileMetadata) => {
                FileRow({
                  item: file,
                  subtitle: formatBytes(file.size) + ' · ' + this.locationLabel(file),
                  showMore: false,
                  onOpen: (selected: FileMetadata) => {
                    openPreviewPage(selected.path);
                  }
                })
              }, (file: FileMetadata) => file.path)
            }
            .width('100%')
          } else {
            Text('暂未发现超过 ' + formatBytes(this.analysis.largeFileThreshold) + ' 的应用文件。')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
              .width('100%')
          }
        }
        .width('100%')
        .padding(18)
        .backgroundColor(COLOR_CARD)
        .borderRadius(22)
        .shadow({ radius: 16, color: CARD_SHADOW, offsetX: 0, offsetY: 6 })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 14 }) {
          SectionHeader({ title: '清理建议' })

          Row({ space: 12 }) {
            Stack() {
              Image($r('app.media.ic_broom'))
                .width(21)
                .height(21)
            }
            .width(40)
            .height(40)
            .borderRadius(13)
            .backgroundColor('#E8FBF2')

            Column({ space: 3 }) {
              Text('应用缓存')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Text(this.cleanup.cacheFiles.length.toString() + ' 个文件 · ' +
                formatBytes(this.cleanup.cacheBytes))
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Button('清理')
              .height(32)
              .fontSize(12)
              .fontColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_PRIMARY_LIGHT)
              .type(ButtonType.Capsule)
              .enabled(this.cleanup.cacheFiles.length > 0)
              .opacity(this.cleanup.cacheFiles.length > 0 ? 1 : 0.4)
              .onClick(() => {
                this.confirmCleanCache();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Divider()
            .color('#EEF3FA')

          Row({ space: 12 }) {
            Stack() {
              Image($r('app.media.ic_archive'))
                .width(21)
                .height(21)
            }
            .width(40)
            .height(40)
            .borderRadius(13)
            .backgroundColor('#FFF6E6')

            Column({ space: 3 }) {
              Text('临时与备份文件')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Text(this.cleanup.tempFiles.length.toString() + ' 个文件 · ' +
                formatBytes(this.cleanup.tempBytes) + ' · 请确认')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
                .maxLines(2)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Button('检查')
              .height(32)
              .fontSize(12)
              .fontColor(COLOR_WARNING)
              .backgroundColor('#FFF6E6')
              .type(ButtonType.Capsule)
              .enabled(this.cleanup.tempFiles.length > 0)
              .opacity(this.cleanup.tempFiles.length > 0 ? 1 : 0.4)
              .onClick(() => {
                this.confirmCleanTemp();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.analysis.staleFileCount > 0) {
            Divider()
              .color('#EEF3FA')
            Row({ space: 8 }) {
              Image($r('app.media.ic_clock'))
                .width(16)
                .height(16)
                .opacity(0.65)
              Text('超过 30 天未修改：' + this.analysis.staleFileCount.toString() + ' 个文件，合计 ' +
                formatBytes(this.analysis.staleBytes))
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
                .lineHeight(18)
                .layoutWeight(1)
            }
            .width('100%')
          }

          Text('清理前都会再次确认。缓存清理只删除 cacheDir；临时/备份文件清理只删除识别出的 .tmp/.bak/.log 等文件，并同步更新收藏与访问记录。')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .lineHeight(17)
            .width('100%')
        }
        .width('100%')
        .padding(18)
        .backgroundColor(COLOR_CARD)
        .borderRadius(22)
        .shadow({ radius: 16, color: CARD_SHADOW, offsetX: 0, offsetY: 6 })
        .alignItems(HorizontalAlign.Start)

        Row({ space: 6 }) {
          Image($r('app.media.ic_shield'))
            .width(14)
            .height(14)
            .opacity(0.55)
          Text('本地分析 · 不上传文件 · 不再展示其他应用的数据')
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
        bottom: 24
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
