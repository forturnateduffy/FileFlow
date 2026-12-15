import {
  categoryLabel,
  FileCategory,
  FileMetadata,
  SortMode,
  StorageRootInfo
} from '../core/CoreTypes';
import {
  basename,
  dirname,
  formatDateTime,
  isSameOrChild,
  joinPath,
  relativeToRoot,
  splitPath
} from '../core/PathTools';
import { sortMetadata } from '../core/FileFlowEngine';
import {
  EmptyState,
  SoftIconButton
} from '../components/CommonComponents';
import { FileGridItem, FileRow } from '../components/FileItems';
import { NameInputDialog } from '../components/NameInputDialog';
import {
  CARD_SHADOW,
  COLOR_BG,
  COLOR_BORDER,
  COLOR_CARD,
  COLOR_FOLDER_BG,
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
  KEY_BROWSER_PATH,
  KEY_BROWSER_ROOT,
  KEY_BROWSER_ROOT_NAME,
  KEY_CLIPBOARD_MODE,
  KEY_CLIPBOARD_NAME,
  KEY_CLIPBOARD_PATH,
  KEY_FILES_VIEW_MODE
} from '../common/AppKeys';
import { AppServices } from '../services/AppServices';
import { ExternalAccessService, ImportResult } from '../services/ExternalAccessService';
import { FileManagerService } from '../services/FileManagerService';
import { PreferencesService } from '../services/PreferencesService';
import { ShareService } from '../services/ShareService';

interface Breadcrumb {
  name: string;
  path: string;
}

interface FilterOption {
  label: string;
  category: FileCategory | null;
}

function clipboardModeLabel(mode: string): string {
  return mode === 'move' ? '移动' : '复制';
}

@Component
export struct FilesView {
  onNavigate: (tab: number) => void = () => {
  };
  @StorageProp('windowWidth') windowWidth: number = 360;
  @StorageProp('dataRevision') @Watch('onDataRevision') dataRevision: number = 0;
  @StorageProp('clipboardMode') clipboardMode: string = '';
  @StorageProp('clipboardPath') clipboardPath: string = '';
  @StorageProp('clipboardName') clipboardName: string = '';

  @State rootPath: string = '';
  @State rootName: string = '应用空间';
  @State currentPath: string = '';
  @State crumbs: Breadcrumb[] = [];
  @State items: FileMetadata[] = [];
  @State visibleItems: FileMetadata[] = [];
  @State favoritePaths: string[] = [];
  @State sortMode: SortMode = SortMode.NAME_ASC;
  @State filterCategory: FileCategory | null = null;
  @State viewMode: string = 'list';
  @State loading: boolean = true;
  @State errorText: string = '';

  private activeDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    const appRoot = AppServices.getRoots()[0];
    const savedRoot = AppStorage.get<string>(KEY_BROWSER_ROOT);
    let root = appRoot;
    if (savedRoot !== undefined) {
      const found = AppServices.findRootForPath(savedRoot);
      if (found !== null) {
        root = found;
      }
    }
    let initialPath = AppStorage.get<string>(KEY_BROWSER_PATH);
    if (initialPath === undefined || AppServices.findRootForPath(initialPath) === null) {
      initialPath = root.path;
    }
    const savedViewMode = AppStorage.get<string>(KEY_FILES_VIEW_MODE);
    if (savedViewMode === 'grid' || savedViewMode === 'list') {
      this.viewMode = savedViewMode;
    } else {
      this.viewMode = this.windowWidth >= 720 ? 'grid' : 'list';
    }
    this.rootPath = root.path;
    this.rootName = root.name;
    this.loadDirectory(initialPath, true);
  }

  onDataRevision(): void {
    if (this.currentPath.length > 0) {
      this.loadDirectory(this.currentPath, false);
    }
  }

  private horizontalPadding(): number {
    return this.windowWidth >= 720 ? 24 : 16;
  }

  private filterLabel(): string {
    return this.filterCategory === null ? '筛选' : categoryLabel(this.filterCategory);
  }

  private folderSummary(): string {
    if (this.loading) {
      return '正在读取文件夹…';
    }
    if (this.errorText.length > 0) {
      return '读取失败';
    }
    return '共 ' + this.items.length.toString() + ' 项 · ' + this.visibleItems.length.toString() + ' 项可见';
  }

  private locationLine(): string {
    const parts: string[] = [];
    for (let i = 0; i < this.crumbs.length; i++) {
      parts.push(this.crumbs[i].name);
    }
    if (parts.length === 0) {
      return this.rootName;
    }
    return parts.join(' / ');
  }

  private buildCrumbs(root: StorageRootInfo, path: string): Breadcrumb[] {
    const crumbs: Breadcrumb[] = [{ name: root.name, path: root.path }];
    const relative = relativeToRoot(root.path, path);
    if (relative === null || relative.length === 0) {
      return crumbs;
    }
    const segments = splitPath(relative);
    let accumulated = root.path;
    for (let i = 0; i < segments.length; i++) {
      accumulated = joinPath(accumulated, segments[i]);
      crumbs.push({ name: segments[i], path: accumulated });
    }
    return crumbs;
  }

  private refreshFavorites(): void {
    const favorites = PreferencesService.getFavorites();
    const paths: string[] = [];
    for (let i = 0; i < favorites.length; i++) {
      paths.push(favorites[i].path);
    }
    this.favoritePaths = paths;
  }

  private isFavorite(path: string): boolean {
    return this.favoritePaths.indexOf(path) >= 0;
  }

  private loadDirectory(path: string, recordVisit: boolean): void {
    this.loading = true;
    this.errorText = '';
    this.currentPath = path;
    AppStorage.setOrCreate(KEY_BROWSER_PATH, path);

    const rootInfo = AppServices.findRootForPath(path);
    if (rootInfo === null) {
      this.items = [];
      this.visibleItems = [];
      this.crumbs = [{ name: this.rootName, path: this.rootPath }];
      this.errorText = '该位置不在允许访问的范围内';
      this.loading = false;
      return;
    }
    this.rootPath = rootInfo.path;
    this.rootName = rootInfo.name;
    AppStorage.setOrCreate(KEY_BROWSER_ROOT, this.rootPath);
    AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, this.rootName);
    this.crumbs = this.buildCrumbs(rootInfo, path);

    try {
      const result = FileManagerService.list(path, this.sortMode);
      this.items = result.items;
      this.refreshFavorites();
      this.applyFilter();
      AppStorage.setOrCreate(KEY_BROWSER_PATH, path);
      AppStorage.setOrCreate(KEY_BROWSER_ROOT, this.rootPath);
      AppStorage.setOrCreate(KEY_BROWSER_ROOT_NAME, this.rootName);
      if (recordVisit) {
        const folderName = path === rootInfo.path ? rootInfo.name : basename(path);
        PreferencesService.recordFolder(path, rootInfo.path, folderName);
      }
    } catch (error) {
      this.items = [];
      this.visibleItems = [];
      this.errorText = readableError(error as Error);
    }
    this.loading = false;
  }

  private applyFilter(): void {
    if (this.filterCategory === null) {
      this.visibleItems = this.items.slice();
      return;
    }
    const filtered: FileMetadata[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.isDirectory || item.category === this.filterCategory) {
        filtered.push(item);
      }
    }
    this.visibleItems = filtered;
  }

  private navigateTo(path: string): void {
    if (path === this.currentPath && this.errorText.length === 0) {
      return;
    }
    this.loadDirectory(path, true);
  }

  private goUp(): void {
    if (this.currentPath === this.rootPath) {
      toastMessage('已经在根目录');
      return;
    }
    const parent = dirname(this.currentPath);
    if (AppServices.findRootForPath(parent) === null) {
      this.loadDirectory(this.rootPath, true);
      return;
    }
    this.loadDirectory(parent, true);
  }

  private switchRoot(root: StorageRootInfo): void {
    this.filterCategory = null;
    this.loadDirectory(root.path, true);
  }

  private setSortMode(mode: SortMode): void {
    this.sortMode = mode;
    this.items = sortMetadata(this.items, mode);
    this.applyFilter();
  }

  private clearFilter(): void {
    this.filterCategory = null;
    this.applyFilter();
  }

  private toggleViewMode(): void {
    this.viewMode = this.viewMode === 'list' ? 'grid' : 'list';
    AppStorage.setOrCreate(KEY_FILES_VIEW_MODE, this.viewMode);
  }

  private gridColumns(): string {
    if (this.windowWidth < 480) {
      return '1fr 1fr 1fr';
    }
    if (this.windowWidth < 840) {
      return '1fr 1fr 1fr 1fr';
    }
    if (this.windowWidth < 1200) {
      return '1fr 1fr 1fr 1fr 1fr';
    }
    return '1fr 1fr 1fr 1fr 1fr 1fr';
  }

  private openItem(item: FileMetadata): void {
    if (item.isDirectory) {
      this.loadDirectory(item.path, true);
    } else {
      openPreviewPage(item.path);
    }
  }

  private clearClipboard(): void {
    AppStorage.setOrCreate(KEY_CLIPBOARD_MODE, '');
    AppStorage.setOrCreate(KEY_CLIPBOARD_PATH, '');
    AppStorage.setOrCreate(KEY_CLIPBOARD_NAME, '');
  }

  private clearClipboardIfAffected(path: string): void {
    if (this.clipboardMode.length > 0 && isSameOrChild(path, this.clipboardPath)) {
      this.clearClipboard();
    }
  }

  private openNameDialog(title: string, initialValue: string, placeholder: string, hint: string,
    confirmText: string, onConfirm: (value: string) => void): void {
    const controller = new CustomDialogController({
      builder: NameInputDialog({
        title: title,
        initialValue: initialValue,
        placeholder: placeholder,
        hint: hint,
        confirmText: confirmText,
        onConfirm: (value: string) => {
          onConfirm(value);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.activeDialog = controller;
    controller.open();
  }

  private promptCreateFile(): void {
    this.openNameDialog('新建文件', '', '例如：会议纪要.txt', '将在当前文件夹创建一个空文件，可稍后编辑内容。', '创建',
      (value: string) => {
        try {
          FileManagerService.createFile(this.currentPath, value, '');
          toastMessage('已创建文件「' + value + '」');
          this.loadDirectory(this.currentPath, false);
        } catch (error) {
          toastMessage(readableError(error as Error));
        }
      });
  }

  private promptCreateFolder(): void {
    this.openNameDialog('新建文件夹', '', '例如：项目资料', '文件夹将创建在当前路径下。', '创建',
      (value: string) => {
        try {
          FileManagerService.createDirectory(this.currentPath, value);
          toastMessage('已创建文件夹「' + value + '」');
          this.loadDirectory(this.currentPath, false);
        } catch (error) {
          toastMessage(readableError(error as Error));
        }
      });
  }

  private promptRename(item: FileMetadata): void {
    this.openNameDialog('重命名', item.name, '输入新的名称', '重命名只修改名称，不会改变所在文件夹。', '保存',
      (value: string) => {
        try {
          const result = FileManagerService.rename(item.path, value);
          this.clearClipboardIfAffected(item.path);
          toastMessage('已重命名为「' + result.name + '」');
          this.loadDirectory(this.currentPath, false);
        } catch (error) {
          toastMessage(readableError(error as Error));
        }
      });
  }

  private setClipboard(mode: string, item: FileMetadata): void {
    AppStorage.setOrCreate(KEY_CLIPBOARD_MODE, mode);
    AppStorage.setOrCreate(KEY_CLIPBOARD_PATH, item.path);
    AppStorage.setOrCreate(KEY_CLIPBOARD_NAME, item.name);
    toastMessage((mode === 'move' ? '已移动到剪贴板' : '已复制到剪贴板') + '，进入目标文件夹后点击“粘贴到此处”');
  }

  private pasteClipboard(): void {
    if (this.clipboardMode.length === 0 || this.clipboardPath.length === 0) {
      return;
    }
    try {
      if (this.clipboardMode === 'copy') {
        const copied = FileManagerService.copy(this.clipboardPath, this.currentPath);
        toastMessage('已粘贴为「' + copied.name + '」');
      } else {
        const moved = FileManagerService.move(this.clipboardPath, this.currentPath);
        toastMessage('已移动到当前文件夹：「' + moved.name + '」');
      }
      this.clearClipboard();
      this.loadDirectory(this.currentPath, false);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private deleteItem(item: FileMetadata): void {
    try {
      FileManagerService.delete(item.path);
      this.clearClipboardIfAffected(item.path);
      toastMessage('已删除「' + item.name + '」');
      this.loadDirectory(this.currentPath, false);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private confirmDelete(item: FileMetadata): void {
    const message = item.isDirectory
      ? '将删除文件夹「' + item.name + '」及其中的全部内容，删除后不可恢复。'
      : '将删除文件「' + item.name + '」，删除后不可恢复。';
    AlertDialog.show({
      title: item.isDirectory ? '删除文件夹' : '删除文件',
      message: message,
      autoCancel: true,
      primaryButton: {
        value: '删除',
        action: () => {
          this.deleteItem(item);
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  private currentFileCount(): number {
    let count = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (!this.items[i].isDirectory) {
        count++;
      }
    }
    return count;
  }

  private doOrganizeCurrent(): void {
    try {
      const result = FileManagerService.organizeDirectory(this.currentPath);
      if (result.moves.length === 0) {
        toastMessage('当前文件夹没有可整理的文件');
      } else {
        toastMessage('已整理 ' + result.moves.length.toString() + ' 个文件，新建 ' +
          result.createdFolders.length.toString() + ' 个分类文件夹');
      }
      this.loadDirectory(this.currentPath, false);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private confirmOrganizeCurrent(): void {
    const fileCount = this.currentFileCount();
    if (fileCount === 0) {
      toastMessage('当前文件夹没有可整理的文件');
      return;
    }
    AlertDialog.show({
      title: '智能整理当前文件夹',
      message: '将把「' + this.locationLine() + '」中的 ' + fileCount.toString() +
        ' 个文件按类型移入 图片 / 视频 / 音频 / 文档 / 压缩包 / 其他 文件夹。\n\n重名文件会自动编号，子文件夹不会被改动，整理结果可在文件页继续手动调整。',
      autoCancel: true,
      primaryButton: {
        value: '开始整理',
        action: () => {
          this.doOrganizeCurrent();
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  private toggleFavorite(item: FileMetadata): void {
    try {
      const favorite = FileManagerService.toggleFavorite(item);
      this.refreshFavorites();
      toastMessage(favorite ? '已收藏「' + item.name + '」' : '已取消收藏');
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private async shareFile(item: FileMetadata): Promise<void> {
    try {
      await ShareService.share(item);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private async performImport(): Promise<void> {
    try {
      const result: ImportResult = await FileManagerService.importFiles(this.currentPath);
      if (result.cancelled) {
        return;
      }
      if (result.imported > 0) {
        toastMessage('已导入 ' + result.imported.toString() + ' 个文件');
        this.loadDirectory(this.currentPath, false);
      }
      if (result.failed > 0) {
        const detail = result.message.length > 0 ? result.message : '部分文件导入失败';
        toastMessage(detail + '（失败 ' + result.failed.toString() + ' 个）');
      }
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private async performAuthorize(): Promise<void> {
    try {
      const root = await ExternalAccessService.authorizeFolder();
      toastMessage('已授权文件夹「' + root.name + '」');
      this.switchRoot(root);
    } catch (error) {
      toastMessage(readableError(error as Error));
    }
  }

  private showAddMenu(): void {
    const sheets: SheetInfo[] = [
      {
        title: '新建文件',
        action: () => {
          this.promptCreateFile();
        }
      },
      {
        title: '新建文件夹',
        action: () => {
          this.promptCreateFolder();
        }
      },
      {
        title: '导入外部文件',
        action: () => {
          this.performImport();
        }
      },
      {
        title: '授权外部文件夹',
        action: () => {
          this.performAuthorize();
        }
      },
      {
        title: '智能整理当前文件夹',
        action: () => {
          this.confirmOrganizeCurrent();
        }
      }
    ];
    ActionSheet.show({
      title: '新建与导入',
      message: '文件会保存到当前文件夹：' + this.locationLine(),
      autoCancel: true,
      confirm: {
        value: '取消',
        action: () => {
        }
      },
      sheets: sheets
    });
  }

  private showRootMenu(): void {
    const roots = AppServices.getRoots();
    const sheets: SheetInfo[] = [];
    for (let i = 0; i < roots.length; i++) {
      const root = roots[i];
      sheets.push({
        title: (root.path === this.rootPath ? '✓ ' : '') + root.name,
        action: () => {
          this.switchRoot(root);
        }
      });
    }
    sheets.push({
      title: '＋ 授权外部文件夹',
      action: () => {
        this.performAuthorize();
      }
    });
    ActionSheet.show({
      title: '选择位置',
      message: '仅可访问应用空间和经系统文件选择器授权的文件夹',
      autoCancel: true,
      confirm: {
        value: '取消',
        action: () => {
        }
      },
      sheets: sheets
    });
  }

  private showSortMenu(): void {
    const sheets: SheetInfo[] = [
      {
        title: (this.sortMode === SortMode.NAME_ASC ? '✓ ' : '') + '名称 A → Z',
        action: () => {
          this.setSortMode(SortMode.NAME_ASC);
        }
      },
      {
        title: (this.sortMode === SortMode.NAME_DESC ? '✓ ' : '') + '名称 Z → A',
        action: () => {
          this.setSortMode(SortMode.NAME_DESC);
        }
      },
      {
        title: (this.sortMode === SortMode.SIZE_DESC ? '✓ ' : '') + '大小：从大到小',
        action: () => {
          this.setSortMode(SortMode.SIZE_DESC);
        }
      },
      {
        title: (this.sortMode === SortMode.TIME_DESC ? '✓ ' : '') + '修改时间：最新优先',
        action: () => {
          this.setSortMode(SortMode.TIME_DESC);
        }
      }
    ];
    ActionSheet.show({
      title: '排序方式',
      message: '文件夹始终显示在文件之前',
      autoCancel: true,
      confirm: {
        value: '取消',
        action: () => {
        }
      },
      sheets: sheets
    });
  }

  private showFilterMenu(): void {
    const options: FilterOption[] = [
      { label: '全部类型', category: null },
      { label: '图片', category: FileCategory.IMAGE },
      { label: '视频', category: FileCategory.VIDEO },
      { label: '音频', category: FileCategory.AUDIO },
      { label: '文档', category: FileCategory.DOCUMENT },
      { label: '压缩包', category: FileCategory.ARCHIVE },
      { label: '其他', category: FileCategory.OTHER }
    ];
    const sheets: SheetInfo[] = [];
    for (let i = 0; i < options.length; i++) {
      const option = options[i];
      sheets.push({
        title: (this.filterCategory === option.category ? '✓ ' : '') + option.label,
        action: () => {
          this.filterCategory = option.category;
          this.applyFilter();
        }
      });
    }
    ActionSheet.show({
      title: '筛选文件类型',
      message: '文件夹会始终保留，以保持目录导航可用',
      autoCancel: true,
      confirm: {
        value: '取消',
        action: () => {
        }
      },
      sheets: sheets
    });
  }

  private showItemActions(item: FileMetadata): void {
    const sheets: SheetInfo[] = [];
    sheets.push({
      title: item.isDirectory ? '打开文件夹' : '打开预览',
      action: () => {
        this.openItem(item);
      }
    });
    sheets.push({
      title: '重命名',
      action: () => {
        this.promptRename(item);
      }
    });
    sheets.push({
      title: '复制（稍后粘贴）',
      action: () => {
        this.setClipboard('copy', item);
      }
    });
    sheets.push({
      title: '移动（稍后粘贴）',
      action: () => {
        this.setClipboard('move', item);
      }
    });
    if (!item.isDirectory) {
      sheets.push({
        title: this.isFavorite(item.path) ? '取消收藏' : '收藏',
        action: () => {
          this.toggleFavorite(item);
        }
      });
      sheets.push({
        title: '分享',
        action: () => {
          this.shareFile(item);
        }
      });
    }
    sheets.push({
      title: '删除',
      action: () => {
        this.confirmDelete(item);
      }
    });
    ActionSheet.show({
      title: item.name,
      message: item.isDirectory ? '文件夹' : formatDateTime(item.mtime) + ' · ' + categoryLabel(item.category),
      autoCancel: true,
      confirm: {
        value: '取消',
        action: () => {
        }
      },
      sheets: sheets
    });
  }

  @Builder
  ClipboardBanner() {
    if (this.clipboardMode.length > 0) {
      Row({ space: 8 }) {
        Image($r('app.media.ic_copy'))
          .width(20)
          .height(20)
        Column({ space: 2 }) {
          Text(clipboardModeLabel(this.clipboardMode) + '：' + this.clipboardName)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('进入目标文件夹后点击“粘贴”')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('粘贴')
          .height(34)
          .fontSize(13)
          .fontColor(Color.White)
          .backgroundColor(COLOR_PRIMARY)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.pasteClipboard();
          })
        Stack() {
          Image($r('app.media.ic_close'))
            .width(16)
            .height(16)
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .onClick(() => {
          this.clearClipboard();
        })
      }
      .width('100%')
      .padding({ left: 12, right: 6, top: 8, bottom: 8 })
      .backgroundColor('#EDF5FF')
      .borderRadius(14)
      .margin({ top: 10 })
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('文件')
              .fontSize(27)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
            Text(this.folderSummary())
              .fontSize(12)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          SoftIconButton({
            icon: $r('app.media.ic_import'),
            buttonSize: 40,
            iconSize: 20,
            onTap: () => {
              this.performImport();
            }
          })
          SoftIconButton({
            icon: $r('app.media.ic_add'),
            buttonSize: 40,
            iconSize: 20,
            onTap: () => {
              this.showAddMenu();
            }
          })
        }
        .width('100%')
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding(), top: 16 })

        Row() {
          Row({ space: 10 }) {
            Stack() {
              Image($r('app.media.ic_folder'))
                .width(21)
                .height(21)
            }
            .width(38)
            .height(38)
            .borderRadius(12)
            .backgroundColor(COLOR_FOLDER_BG)

            Column({ space: 2 }) {
              Text('当前位置')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
              Text(this.locationLine())
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Image($r('app.media.ic_chevron_down'))
              .width(17)
              .height(17)
              .opacity(0.6)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)
          .shadow({ radius: 12, color: CARD_SHADOW, offsetX: 0, offsetY: 4 })
          .onClick(() => {
            this.showRootMenu();
          })
        }
        .width('100%')
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding(), top: 12 })

        Scroll() {
          Row({ space: 2 }) {
            ForEach(this.crumbs, (crumb: Breadcrumb, index: number) => {
              Row({ space: 2 }) {
                Text(crumb.name)
                  .fontSize(12)
                  .fontColor(crumb.path === this.currentPath ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
                  .fontWeight(crumb.path === this.currentPath ? FontWeight.Medium : FontWeight.Regular)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(crumb.path === this.currentPath ? COLOR_PRIMARY_LIGHT : '#00FFFFFF')
                  .borderRadius(10)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => {
                    this.navigateTo(crumb.path);
                  })
                if (index < this.crumbs.length - 1) {
                  Image($r('app.media.ic_chevron_right'))
                    .width(12)
                    .height(12)
                    .opacity(0.4)
                }
              }
              .alignItems(VerticalAlign.Center)
            }, (crumb: Breadcrumb) => crumb.path)
          }
          .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(40)
        .margin({ top: 4 })

        Row({ space: 8 }) {
          Row({ space: 5 }) {
            Image($r('app.media.ic_sort'))
              .width(15)
              .height(15)
            Text('排序')
              .fontSize(12)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .height(34)
          .padding({ left: 10, right: 10 })
          .backgroundColor(COLOR_CARD)
          .borderRadius(12)
          .border({ width: 1, color: COLOR_BORDER })
          .onClick(() => {
            this.showSortMenu();
          })

          Row({ space: 5 }) {
            Image($r('app.media.ic_filter'))
              .width(15)
              .height(15)
            Text(this.filterLabel())
              .fontSize(12)
              .fontColor(this.filterCategory === null ? COLOR_TEXT_SECONDARY : COLOR_PRIMARY)
              .maxLines(1)
          }
          .height(34)
          .padding({ left: 10, right: 10 })
          .backgroundColor(this.filterCategory === null ? COLOR_CARD : COLOR_PRIMARY_LIGHT)
          .borderRadius(12)
          .border({ width: 1, color: this.filterCategory === null ? COLOR_BORDER : '#BFD7FF' })
          .onClick(() => {
            this.showFilterMenu();
          })

          Blank()

          Row({ space: 5 }) {
            Image(this.viewMode === 'list' ? $r('app.media.ic_grid') : $r('app.media.ic_list'))
              .width(16)
              .height(16)
            Text(this.viewMode === 'list' ? '网格' : '列表')
              .fontSize(12)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .height(34)
          .padding({ left: 10, right: 10 })
          .backgroundColor(COLOR_CARD)
          .borderRadius(12)
          .border({ width: 1, color: COLOR_BORDER })
          .onClick(() => {
            this.toggleViewMode();
          })
        }
        .width('100%')
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        .margin({ top: 6 })

        if (this.clipboardMode.length > 0) {
          Column() {
            this.ClipboardBanner()
          }
          .width('100%')
          .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        }

        if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(36)
              .height(36)
              .color(COLOR_PRIMARY)
            Text('正在读取文件夹…')
              .fontSize(13)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0) {
          Column({ space: 12 }) {
            Stack() {
              Image($r('app.media.ic_info'))
                .width(32)
                .height(32)
            }
            .width(68)
            .height(68)
            .borderRadius(22)
            .backgroundColor('#FFF1F1')
            Text('无法读取这个位置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
            Text(this.errorText)
              .fontSize(14)
              .fontColor(COLOR_TEXT_SECONDARY)
              .textAlign(TextAlign.Center)
              .lineHeight(21)
            Text('请确认文件夹仍然存在；外部文件夹需要重新授权后才能继续访问。')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
              .textAlign(TextAlign.Center)
              .lineHeight(18)
              .constraintSize({ maxWidth: 330 })
            Row({ space: 10 }) {
              Button('重试')
                .height(40)
                .fontSize(14)
                .fontColor(Color.White)
                .backgroundColor(COLOR_PRIMARY)
                .type(ButtonType.Capsule)
                .onClick(() => {
                  this.loadDirectory(this.currentPath, false);
                })
              if (this.currentPath !== this.rootPath) {
                Button('返回上级')
                  .height(40)
                  .fontSize(14)
                  .fontColor(COLOR_PRIMARY)
                  .backgroundColor(COLOR_PRIMARY_LIGHT)
                  .type(ButtonType.Capsule)
                  .onClick(() => {
                    this.goUp();
                  })
              }
            }
            .margin({ top: 4 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        } else if (this.items.length === 0) {
          Column() {
            EmptyState({
              icon: $r('app.media.ic_folder_plus'),
              title: '这里还是空的',
              hint: '点击右下角的 + 新建文件或文件夹，也可以从系统文件选择器导入文件。',
              actionLabel: '新建文件',
              onAction: () => {
                this.promptCreateFile();
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        } else if (this.visibleItems.length === 0) {
          Column() {
            EmptyState({
              icon: $r('app.media.ic_filter'),
              title: '当前筛选下没有文件',
              hint: '文件夹会保留显示。可以清除筛选查看全部项目。',
              actionLabel: '清除筛选',
              onAction: () => {
                this.clearFilter();
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
        } else if (this.viewMode === 'list') {
          List({ space: 8 }) {
            ForEach(this.visibleItems, (item: FileMetadata) => {
              ListItem() {
                FileRow({
                  item: item,
                  favorite: this.isFavorite(item.path),
                  showMore: true,
                  showFavorite: true,
                  onOpen: (selected: FileMetadata) => {
                    this.openItem(selected);
                  },
                  onMore: (selected: FileMetadata) => {
                    this.showItemActions(selected);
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
            top: 8,
            bottom: 92
          })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        } else {
          Grid() {
            ForEach(this.visibleItems, (item: FileMetadata) => {
              GridItem() {
                FileGridItem({
                  item: item,
                  favorite: this.isFavorite(item.path),
                  showMore: true,
                  onOpen: (selected: FileMetadata) => {
                    this.openItem(selected);
                  },
                  onMore: (selected: FileMetadata) => {
                    this.showItemActions(selected);
                  }
                })
              }
            }, (item: FileMetadata) => item.path)
          }
          .columnsTemplate(this.gridColumns())
          .columnsGap(10)
          .rowsGap(10)
          .width('100%')
          .layoutWeight(1)
          .padding({
            left: this.horizontalPadding(),
            right: this.horizontalPadding(),
            top: 8,
            bottom: 92
          })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')

      Stack() {
        Image($r('app.media.ic_add_white'))
          .width(25)
          .height(25)
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .linearGradient({ angle: 135, colors: [['#2563EB', 0.0], ['#3B82F6', 1.0]] })
      .shadow({ radius: 18, color: '#402563EB', offsetX: 0, offsetY: 8 })
      .margin({ right: this.windowWidth >= 720 ? 28 : 20, bottom: 22 })
      .onClick(() => {
        this.showAddMenu();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
  }
}
