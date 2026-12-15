import window from '@ohos.window';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@ohos.base';
import {
  COLOR_BG,
  COLOR_BORDER,
  COLOR_CARD,
  COLOR_PRIMARY,
  COLOR_PRIMARY_LIGHT,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/UiConstants';
import {
  KEY_DATA_REVISION,
  KEY_WINDOW_WIDTH,
  TAB_ANALYSIS,
  TAB_ASSISTANT,
  TAB_FILES,
  TAB_HOME,
  TAB_SEARCH
} from '../common/AppKeys';
import { AppServices } from '../services/AppServices';
import { DemoDataService } from '../services/DemoDataService';
import { ExternalAccessService } from '../services/ExternalAccessService';
import { HomeView } from '../views/HomeView';
import { FilesView } from '../views/FilesView';
import { SearchView } from '../views/SearchView';
import { AnalysisView } from '../views/AnalysisView';
import { AssistantView } from '../views/AssistantView';

@Entry
@Component
struct Index {
  @State currentTab: number = TAB_HOME;
  @State isWide: boolean = false;
  private windowInstance: window.Window | null = null;
  private hasShownOnce: boolean = false;
  private windowSizeCallback: (size: window.Size) => void = (size: window.Size) => {
  };

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    AppServices.init(context);
    DemoDataService.ensureDemoData();
    ExternalAccessService.restorePermissions();
    const storedWidth = AppStorage.get<number>(KEY_WINDOW_WIDTH);
    if (storedWidth === undefined) {
      AppStorage.setOrCreate(KEY_WINDOW_WIDTH, 360);
      this.isWide = false;
    } else {
      this.isWide = storedWidth >= 720;
    }
    this.setupWindow(context);
  }

  aboutToDisappear(): void {
    if (this.windowInstance !== null) {
      try {
        this.windowInstance.off('windowSizeChange', this.windowSizeCallback);
      } catch (error) {
        // The window may already be gone during app teardown.
      }
    }
  }

  onPageShow(): void {
    if (this.hasShownOnce) {
      const current = AppStorage.get<number>(KEY_DATA_REVISION);
      AppStorage.setOrCreate(KEY_DATA_REVISION, (current === undefined ? 0 : current) + 1);
    }
    this.hasShownOnce = true;
  }

  private setupWindow(context: common.UIAbilityContext): void {
    window.getLastWindow(context).then((windowInstance: window.Window) => {
      this.windowInstance = windowInstance;
      const widthVp = px2vp(windowInstance.getWindowProperties().windowRect.width);
      AppStorage.setOrCreate(KEY_WINDOW_WIDTH, widthVp);
      this.isWide = widthVp >= 720;
      this.windowSizeCallback = (size: window.Size) => {
        const nextWidthVp = px2vp(size.width);
        AppStorage.setOrCreate(KEY_WINDOW_WIDTH, nextWidthVp);
        this.isWide = nextWidthVp >= 720;
      };
      windowInstance.on('windowSizeChange', this.windowSizeCallback);
    }).catch((error: BusinessError) => {
      // The stored/default width still keeps the UI usable.
    });
  }

  private switchTab(tab: number): void {
    this.currentTab = tab;
  }

  @Builder
  ContentArea() {
    if (this.currentTab === TAB_HOME) {
      HomeView({ onNavigate: (tab: number) => {
        this.switchTab(tab);
      } })
    } else if (this.currentTab === TAB_FILES) {
      FilesView({ onNavigate: (tab: number) => {
        this.switchTab(tab);
      } })
    } else if (this.currentTab === TAB_SEARCH) {
      SearchView({ onNavigate: (tab: number) => {
        this.switchTab(tab);
      } })
    } else if (this.currentTab === TAB_ANALYSIS) {
      AnalysisView({ onNavigate: (tab: number) => {
        this.switchTab(tab);
      } })
    } else {
      AssistantView({ onNavigate: (tab: number) => {
        this.switchTab(tab);
      } })
    }
  }

  @Builder
  BottomNavItem(tab: number, label: string, icon: Resource) {
    Column({ space: 2 }) {
      Stack() {
        if (this.currentTab === tab) {
          Row()
            .width(46)
            .height(28)
            .borderRadius(14)
            .backgroundColor(COLOR_PRIMARY_LIGHT)
        }
        Image(icon)
          .width(23)
          .height(23)
          .opacity(this.currentTab === tab ? 1 : 0.58)
      }
      .width(50)
      .height(30)

      Text(label)
        .fontSize(11)
        .fontWeight(this.currentTab === tab ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.currentTab === tab ? COLOR_PRIMARY : COLOR_TEXT_TERTIARY)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.switchTab(tab);
    })
  }

  @Builder
  BottomNav() {
    Row() {
      this.BottomNavItem(TAB_HOME, '首页', $r('app.media.ic_home'))
      this.BottomNavItem(TAB_FILES, '文件', $r('app.media.ic_files'))
      this.BottomNavItem(TAB_SEARCH, '搜索', $r('app.media.ic_search'))
      this.BottomNavItem(TAB_ANALYSIS, '分析', $r('app.media.ic_analysis'))
      this.BottomNavItem(TAB_ASSISTANT, '助手', $r('app.media.ic_assistant'))
    }
    .width('100%')
    .height(64)
    .backgroundColor(COLOR_CARD)
    .border({ width: { top: 1 }, color: COLOR_BORDER })
  }

  @Builder
  SideNavItem(tab: number, label: string, icon: Resource) {
    Column({ space: 4 }) {
      Stack() {
        Image(icon)
          .width(23)
          .height(23)
          .opacity(this.currentTab === tab ? 1 : 0.55)
      }
      .width(46)
      .height(30)
      .borderRadius(14)
      .backgroundColor(this.currentTab === tab ? COLOR_PRIMARY_LIGHT : '#00FFFFFF')

      Text(label)
        .fontSize(12)
        .fontWeight(this.currentTab === tab ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.currentTab === tab ? COLOR_PRIMARY : COLOR_TEXT_TERTIARY)
    }
    .width(88)
    .height(68)
    .justifyContent(FlexAlign.Center)
    .borderRadius(18)
    .backgroundColor(this.currentTab === tab ? '#F8FBFF' : '#00FFFFFF')
    .onClick(() => {
      this.switchTab(tab);
    })
  }

  @Builder
  SideNav() {
    Column() {
      Column({ space: 6 }) {
        Image($r('app.media.entry_icon'))
          .width(46)
          .height(46)
          .borderRadius(14)
        Text('FileFlow')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
      }
      .margin({ top: 8, bottom: 22 })

      this.SideNavItem(TAB_HOME, '首页', $r('app.media.ic_home'))
      this.SideNavItem(TAB_FILES, '文件', $r('app.media.ic_files'))
      this.SideNavItem(TAB_SEARCH, '搜索', $r('app.media.ic_search'))
      this.SideNavItem(TAB_ANALYSIS, '分析', $r('app.media.ic_analysis'))
      this.SideNavItem(TAB_ASSISTANT, '助手', $r('app.media.ic_assistant'))
      Blank()
      Column({ space: 4 }) {
        Image($r('app.media.ic_shield'))
          .width(19)
          .height(19)
          .opacity(0.65)
        Text('本地处理')
          .fontSize(10)
          .fontColor(COLOR_TEXT_SECONDARY)
        Text('守护隐私')
          .fontSize(10)
          .fontColor(COLOR_TEXT_SECONDARY)
      }
      .margin({ bottom: 10 })
    }
    .width(112)
    .height('100%')
    .padding({ top: 18, bottom: 16, left: 8, right: 8 })
    .backgroundColor(COLOR_CARD)
    .border({ width: { right: 1 }, color: COLOR_BORDER })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    if (this.isWide) {
      Row() {
        this.SideNav()
        Column() {
          this.ContentArea()
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(COLOR_BG)
    } else {
      Column() {
        Column() {
          this.ContentArea()
        }
        .layoutWeight(1)
        .width('100%')

        this.BottomNav()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(COLOR_BG)
    }
  }
}
