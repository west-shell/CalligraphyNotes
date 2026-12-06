package com.weshell.calligraphynotes

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode

class MainActivity: FlutterActivity() {
    // WSA 的 SurfaceView 缓冲队列有概率卡住（弹窗动画冻结直到点击），
    // TextureView 走普通纹理合成路径绕开该竞态
    override fun getRenderMode(): RenderMode = RenderMode.texture
}
