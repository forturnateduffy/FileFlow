import fs from '@ohos.file.fs';
import { AppServices } from './AppServices';
import { PreferencesService } from './PreferencesService';
import { joinPath } from '../core/PathTools';

interface DemoAsset {
  rawName: string;
  displayName: string;
}

const DEMO_FOLDER = '示例文件';
const EMPTY_FOLDER = '空文件夹';

const DEMO_ASSETS: DemoAsset[] = [
  { rawName: 'guide.txt', displayName: '使用说明.txt' },
  { rawName: 'plan.md', displayName: '项目计划.md' },
  { rawName: 'data.json', displayName: '示例数据.json' },
  { rawName: 'sample.png', displayName: '示例图片.png' },
  { rawName: 'sample.wav', displayName: '示例音频.wav' },
  { rawName: 'sample.pdf', displayName: '示例文档.pdf' },
  { rawName: 'archive.zip', displayName: '资料归档.zip' }
];

/**
 * Creates a small set of real, locally authored demo files on first launch.
 * It never overwrites user data; the seeded flag is stored in preferences.
 */
export class DemoDataService {
  static ensureDemoData(): void {
    if (PreferencesService.isDemoSeeded()) {
      return;
    }
    try {
      const engine = AppServices.getEngine();
      const context = AppServices.requireContext();
      const demoFolderPath = joinPath(AppServices.userRoot, DEMO_FOLDER);
      if (!engine.describe(AppServices.userRoot).isDirectory) {
        return;
      }
      if (!fs.accessSync(demoFolderPath)) {
        engine.createDirectory(AppServices.userRoot, DEMO_FOLDER);
      }
      for (let i = 0; i < DEMO_ASSETS.length; i++) {
        const asset = DEMO_ASSETS[i];
        const target = joinPath(demoFolderPath, asset.displayName);
        if (fs.accessSync(target)) {
          continue;
        }
        const bytes = context.resourceManager.getRawFileContentSync('demo/' + asset.rawName);
        const file = fs.openSync(target,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
        try {
          const content = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
          fs.writeSync(file.fd, content);
        } finally {
          fs.closeSync(file);
        }
      }
      if (!fs.accessSync(joinPath(AppServices.userRoot, EMPTY_FOLDER))) {
        engine.createDirectory(AppServices.userRoot, EMPTY_FOLDER);
      }
      PreferencesService.setDemoSeeded(true);
    } catch (error) {
      // Demo seeding is a convenience; real file management still works if it
      // fails. The flag is intentionally left unset so it can retry next launch.
    }
  }
}
