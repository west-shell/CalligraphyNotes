# 练字笔记 (CalligraphyNotes)

一款中文硬笔书法练字应用，基于 Flutter 开发，支持 Android 与 HarmonyOS。

## 功能

- **诗文练习**：内置常用字、唐诗、宋词、古文、佛经、论语、诗经、元曲、歌词九类诗文，支持自定义诗文与收藏
- **三种模式**：描红、临摹（隔行临摹 / 角标临摹）、空写
- **多种字格**：米字格、田字格、九宫格、方格、横线、无格线
- **字体管理**：支持导入自定义字体
- **作品留存**：草稿自动保存，练习作品可保存至历史、导出为图片
- **主题切换**：浅色 / 深色 / 跟随系统

## 项目结构

```
lib/                # Dart 源码
  screens/          # 各页面（首页、诗文库、练字、字体、历史、设置等）
  models.dart       # 数据模型（诗文、练习模式、字格样式等）
  page_renderer.dart    # 练习页面渲染
  practice_controller.dart  # 练习控制器
  works_repository.dart # 作品保存
assets/data/        # 内置诗文 JSON
android/            # Android 平台工程
ohos/               # HarmonyOS 平台工程
```

## 运行与构建

```bash
flutter pub get

# Android
flutter run
flutter build apk

# HarmonyOS（需使用 OpenHarmony 版 Flutter SDK）
flutter run
flutter build hap
```

## 依赖说明

- 设置持久化：`shared_preferences`（Android/iOS），鸿蒙端由 `shared_preferences_ohos` 提供 `implements` 实现
