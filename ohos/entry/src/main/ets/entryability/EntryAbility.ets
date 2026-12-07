
import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { WorksChannel } from '../plugins/WorksChannel';
import { FontsChannel } from '../plugins/FontsChannel';

export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)
    WorksChannel.registerWith(this.context, flutterEngine)
    FontsChannel.registerWith(this.context, flutterEngine)
  }
}
