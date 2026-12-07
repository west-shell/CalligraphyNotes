// works 通道鸿蒙侧实现：saveImage / listWorks / deleteWork / exportToLocal
// 对应 Android 侧 MainActivity.kt，Dart 侧 works_repository.dart / export_image.dart

import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { dataSharePredicates } from '@kit.ArkData';
import {
  FlutterEngine,
  MethodCall,
  MethodChannel,
  MethodCallHandler,
  MethodResult
} from '@ohos/flutter_ohos';

const WORKS_CHANNEL_NAME = 'calligraphynotes/works';
// 媒体库没有目录概念，用标题前缀标识本应用保存的作品
const WORK_TITLE_PREFIX = '练字_';
const WORKS_PERMISSIONS: Array<Permissions> = [
  'ohos.permission.READ_IMAGEVIDEO',
  'ohos.permission.WRITE_IMAGEVIDEO'
];

export class WorksChannel {
  static registerWith(context: common.UIAbilityContext, flutterEngine: FlutterEngine): void {
    const channel = new MethodChannel(
      flutterEngine.getDartExecutor().getBinaryMessenger(),
      WORKS_CHANNEL_NAME
    );
    channel.setMethodCallHandler(new WorksCallHandler(context));
  }
}

class WorksCallHandler implements MethodCallHandler {
  private context: common.UIAbilityContext;
  private permissionPromise: Promise<void> | null = null;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'saveImage':
        this.saveImage(call, result);
        break;
      case 'listWorks':
        this.listWorks(result);
        break;
      case 'deleteWork':
        this.deleteWork(call, result);
        break;
      case 'exportToLocal':
        this.exportToLocal(call, result);
        break;
      default:
        result.notImplemented();
        break;
    }
  }

  /// 通道参数统一为 Map<string, Object>
  private static argsMap(call: MethodCall): Map<string, Object> {
    return call.args as Map<string, Object>;
  }

  /// 导出图片：Dart 侧渲染 PNG 字节，这里创建媒体资产并写入
  private async saveImage(call: MethodCall, result: MethodResult): Promise<void> {
    try {
      const args = WorksCallHandler.argsMap(call);
      const nameValue = args.get('name');
      const bytesValue = args.get('bytes');
      if (typeof nameValue !== 'string' || nameValue.length === 0 ||
        !(bytesValue instanceof Uint8Array)) {
        result.error('bad_args', 'bytes/name required', null);
        return;
      }
      await this.ensurePermissions();
      const title = WORK_TITLE_PREFIX + WorksCallHandler.titleFromFileName(nameValue);
      const phHelper = photoAccessHelper.getPhotoAccessHelper(this.context);
      const request = photoAccessHelper.MediaAssetChangeRequest.createAssetRequest(
        this.context,
        photoAccessHelper.PhotoType.IMAGE,
        'png',
        { title: title }
      );
      await phHelper.applyChanges(request);
      const asset = request.getAsset();
      const file = await fileIo.open(asset.uri, fileIo.OpenMode.READ_WRITE);
      const buffer = new ArrayBuffer(bytesValue.byteLength);
      new Uint8Array(buffer).set(bytesValue);
      await fileIo.write(file.fd, buffer);
      await fileIo.close(file);
      result.success(asset.uri);
    } catch (error) {
      const err = error as BusinessError;
      result.error('save_failed', WorksCallHandler.errorMessage(err), null);
    }
  }

  /// 列出本应用保存的全部作品（标题前缀过滤，时间倒序）
  private async listWorks(result: MethodResult): Promise<void> {
    try {
      await this.ensurePermissions();
      const phHelper = photoAccessHelper.getPhotoAccessHelper(this.context);
      const predicates = new dataSharePredicates.DataSharePredicates();
      predicates.like(photoAccessHelper.PhotoKeys.TITLE, WORK_TITLE_PREFIX + '%');
      predicates.orderByDesc(photoAccessHelper.PhotoKeys.DATE_ADDED);
      const fetchOptions: photoAccessHelper.FetchOptions = {
        fetchColumns: [
          photoAccessHelper.PhotoKeys.TITLE,
          photoAccessHelper.PhotoKeys.SIZE,
          photoAccessHelper.PhotoKeys.DATE_ADDED,
          photoAccessHelper.PhotoKeys.DISPLAY_NAME
        ],
        predicates: predicates
      };
      const fetchResult = await phHelper.getAssets(fetchOptions);
      const assets = await fetchResult.getAllObjects();
      const worksDir = `${this.context.cacheDir}/works`;
      const works: Array<Record<string, Object>> = [];
      for (const asset of assets) {
        const display = asset.displayName;
        const entry: Record<string, Object> = {
          'uri': asset.uri,
          'name': display.startsWith(WORK_TITLE_PREFIX)
            ? display.substring(WORK_TITLE_PREFIX.length) : display,
          'path': await WorksCallHandler.copyToCache(worksDir, asset.uri, display),
          'dateMs': WorksCallHandler.toNumber(asset.get(photoAccessHelper.PhotoKeys.DATE_ADDED)) * 1000,
          'size': WorksCallHandler.toNumber(asset.get(photoAccessHelper.PhotoKeys.SIZE))
        };
        works.push(entry);
      }
      fetchResult.close();
      result.success(works);
    } catch (error) {
      const err = error as BusinessError;
      result.error('list_failed', WorksCallHandler.errorMessage(err), null);
    }
  }

  /// 删除单个作品（进系统回收站）
  private async deleteWork(call: MethodCall, result: MethodResult): Promise<void> {
    try {
      const args = WorksCallHandler.argsMap(call);
      const uriValue = args.get('uri');
      if (typeof uriValue !== 'string' || uriValue.length === 0) {
        result.error('bad_args', 'uri required', null);
        return;
      }
      await this.ensurePermissions();
      await photoAccessHelper.MediaAssetChangeRequest.deleteAssets(this.context, [uriValue]);
      result.success(1);
    } catch (error) {
      const err = error as BusinessError;
      result.error('delete_failed', WorksCallHandler.errorMessage(err), null);
    }
  }

  /// 导出作品到用户选择的位置（鸿蒙无公共 Download 目录，走系统保存选择器）
  private async exportToLocal(call: MethodCall, result: MethodResult): Promise<void> {
    try {
      const args = WorksCallHandler.argsMap(call);
      const uriValue = args.get('uri');
      const nameValue = args.get('name');
      if (typeof uriValue !== 'string' || uriValue.length === 0 ||
        typeof nameValue !== 'string' || nameValue.length === 0) {
        result.error('bad_args', 'uri/name required', null);
        return;
      }
      const docPicker = new picker.DocumentViewPicker(this.context);
      const saveOptions: picker.DocumentSaveOptions = {
        newFileNames: [nameValue]
      };
      const destUris = await docPicker.save(saveOptions);
      if (destUris.length === 0 || destUris[0].length === 0) {
        result.error('canceled', '已取消导出', null);
        return;
      }
      await this.ensurePermissions();
      const destUri = destUris[0];
      await fileIo.copy(uriValue, destUri);
      result.success(destUri);
    } catch (error) {
      const err = error as BusinessError;
      result.error('export_failed', WorksCallHandler.errorMessage(err), null);
    }
  }

  /// 申请媒体库读写权限（并发请求合并为一次，失败后允许重试）
  private ensurePermissions(): Promise<void> {
    if (this.permissionPromise === null) {
      this.permissionPromise = this.requestPermissions();
    }
    return this.permissionPromise;
  }

  private async requestPermissions(): Promise<void> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const res = await atManager.requestPermissionsFromUser(this.context, WORKS_PERMISSIONS);
      for (const auth of res.authResults) {
        if (auth !== 0) {
          throw new Error('存储权限被拒绝，请在系统设置中授权');
        }
      }
    } catch (error) {
      this.permissionPromise = null;
      throw error as Error;
    }
  }

  /// 文件名（含 .png）转合法媒体资产标题（不带扩展名）
  private static titleFromFileName(name: string): string {
    let title = name;
    const dot = title.lastIndexOf('.');
    if (dot > 0) {
      title = title.substring(0, dot);
    }
    title = title.replace(/[\\/:*?"'`<>|{}[\]]/g, '');
    if (title.length > 200) {
      title = title.substring(0, 200);
    }
    return title.length > 0 ? title : '作品';
  }

  private static toNumber(value: photoAccessHelper.MemberType): number {
    if (typeof value === 'number') {
      return value;
    }
    if (typeof value === 'string') {
      const parsed = Number(value);
      return Number.isNaN(parsed) ? 0 : parsed;
    }
    return 0;
  }

  /// 复制媒体资产到应用缓存目录，供 Flutter Image.file 预览；失败返回空字符串
  private static async copyToCache(worksDir: string, uri: string, displayName: string): Promise<string> {
    try {
      if (!fileIo.accessSync(worksDir)) {
        fileIo.mkdirSync(worksDir);
      }
      const dest = `${worksDir}/${displayName}`;
      await fileIo.copy(uri, dest);
      return dest;
    } catch (error) {
      return '';
    }
  }

  private static errorMessage(err: BusinessError): string {
    return err.message ?? '未知错误';
  }
}
