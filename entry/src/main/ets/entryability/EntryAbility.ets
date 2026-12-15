import UIAbility from '@ohos.app.ability.UIAbility';
import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import Want from '@ohos.app.ability.Want';
import window from '@ohos.window';
import { BusinessError } from '@ohos.base';
import { AppServices } from '../services/AppServices';
import { DemoDataService } from '../services/DemoDataService';
import { ExternalAccessService } from '../services/ExternalAccessService';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppServices.init(this.context);
    DemoDataService.ensureDemoData();
    ExternalAccessService.restorePermissions();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (error: BusinessError) => {
      if (error.code !== 0) {
        console.error('FileFlow: failed to load Index page, code=' + error.code);
      }
    });
  }
}
