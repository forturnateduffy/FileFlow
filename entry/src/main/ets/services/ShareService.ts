import Want from '@ohos.app.ability.Want';
import wantConstant from '@ohos.app.ability.wantConstant';
import { FileFlowError, FileFlowErrorCode, FileMetadata } from '../core/CoreTypes';
import { mimeTypeForName } from '../core/PathTools';
import { AppServices } from './AppServices';

/**
 * Shares a file through an implicit ohos.want.action.sendData Want with a
 * one-shot read URI grant. The receiving app decides whether it can handle the
 * MIME type; FileFlow never grants more than read access.
 */
export class ShareService {
  static async share(file: FileMetadata): Promise<void> {
    if (file.isDirectory) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '文件夹暂不支持直接分享，请压缩后再分享');
    }
    const context = AppServices.requireContext();
    const want: Want = {
      action: 'ohos.want.action.sendData',
      uri: AppServices.toFileUri(file.path),
      type: mimeTypeForName(file.name),
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION
    };
    try {
      await context.startAbility(want);
    } catch (error) {
      throw new FileFlowError(FileFlowErrorCode.INVALID_OPERATION, '未找到可接收该文件的应用，或系统分享服务不可用');
    }
  }
}
