// fonts 通道鸿蒙侧实现：pickFont / getFontsDir
// 对应 Android 侧 MainActivity.kt，Dart 侧 custom_font_store.dart

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import {
  FlutterEngine,
  MethodCall,
  MethodChannel,
  MethodCallHandler,
  MethodResult
} from '@ohos/flutter_ohos';

const FONTS_CHANNEL_NAME = 'calligraphynotes/fonts';

export class FontsChannel {
  static registerWith(context: common.UIAbilityContext, flutterEngine: FlutterEngine): void {
    const channel = new MethodChannel(
      flutterEngine.getDartExecutor().getBinaryMessenger(),
      FONTS_CHANNEL_NAME
    );
    channel.setMethodCallHandler(new FontsCallHandler(context));
  }
}

class FontsCallHandler implements MethodCallHandler {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'getFontsDir':
        try {
          result.success(this.fontsDir());
        } catch (error) {
          const err = error as BusinessError;
          result.error('dir_failed', err.message ?? '创建字体目录失败', null);
        }
        break;
      case 'pickFont':
        this.pickFont(result);
        break;
      default:
        result.notImplemented();
        break;
    }
  }

  /// 自定义字体目录（files/custom_fonts）
  private fontsDir(): string {
    const dir = `${this.context.filesDir}/custom_fonts`;
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir);
    }
    return dir;
  }

  /// 系统选择器批量挑选 ttf/otf，逐个复制进字体目录的临时名；
  /// 取消返回 null；返回 [{path, name}] 列表（path 为临时文件，
  /// Dart 校验/查重通过后原子改名为正式文件，单个失败跳过）
  private async pickFont(result: MethodResult): Promise<void> {
    try {
      const docPicker = new picker.DocumentViewPicker(this.context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 100;
      options.fileSuffixFilters = ['ttf', 'otf'];
      const uris: Array<string> = await docPicker.select(options);
      if (uris.length === 0) {
        result.success(null);
        return;
      }
      const entries: Array<Record<string, Object>> = [];
      for (let i = 0; i < uris.length; i++) {
        const srcUri = uris[i];
        if (srcUri.length === 0) {
          continue;
        }
        try {
          const displayName = FontsCallHandler.displayNameOf(srcUri);
          // 先落临时名，避免复制阶段覆盖已有字体
          const staged = `${this.fontsDir()}/.tmp_import_${entries.length}_${displayName}`;
          if (fileIo.accessSync(staged)) {
            fileIo.unlinkSync(staged);
          }
          await FontsCallHandler.copyFile(srcUri, staged);
          const entry: Record<string, Object> = {
            'path': staged,
            'name': displayName
          };
          entries.push(entry);
        } catch (error) {
          // 单个文件失败跳过，继续处理其余
        }
      }
      result.success(entries);
    } catch (error) {
      const err = error as BusinessError;
      result.error('pick_failed', `${err.code}: ${err.message ?? '选择字体失败'}`, null);
    }
  }

  /// fd 分块复制：src 支持 docs/media URI，dest 为应用沙箱路径
  /// （fs.copy 在 URI→沙箱路径场景报 13900020 输入参数不可用，故走 open/read/write）
  private static async copyFile(srcUri: string, dest: string): Promise<void> {
    const srcFile = await fileIo.open(srcUri, fileIo.OpenMode.READ_ONLY);
    try {
      const destFile = await fileIo.open(dest, fileIo.OpenMode.READ_WRITE |
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        const chunkSize = 524288; // 512KB
        const buffer = new ArrayBuffer(chunkSize);
        let bytesRead = await fileIo.read(srcFile.fd, buffer);
        while (bytesRead > 0) {
          await fileIo.write(destFile.fd, buffer.slice(0, bytesRead));
          bytesRead = await fileIo.read(srcFile.fd, buffer);
        }
      } finally {
        await fileIo.close(destFile);
      }
    } finally {
      await fileIo.close(srcFile);
    }
  }

  /// 从选择器 URI 解析文件名；解析失败时用时间戳兜底
  private static displayNameOf(srcUri: string): string {
    const fallback = `custom_${Date.now()}.ttf`;
    let name = srcUri;
    const query = name.indexOf('?');
    if (query >= 0) {
      name = name.substring(0, query);
    }
    const slash = name.lastIndexOf('/');
    if (slash >= 0) {
      name = name.substring(slash + 1);
    }
    try {
      name = decodeURIComponent(name);
    } catch (error) {
      // 保留原名
    }
    name = FontsCallHandler.sanitize(name);
    return name.length > 0 ? name : fallback;
  }

  /// 去除文件名中的路径分隔符等非法字符
  private static sanitize(name: string): string {
    const cleaned = name.replace(/[\\/:*?"'`<>|]/g, '_').trim();
    return cleaned.length > 0 ? cleaned : `custom_${Date.now()}.ttf`;
  }
}
