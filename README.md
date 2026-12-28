<p align="center">
  <img src="assets/jelly.png" width="160" alt="控制中心果冻弹跳" />
</p>

<h1 align="center">控制中心果冻弹跳</h1>

<p align="center">作者：<b>Pgg</b> · 适配 iOS 15.0 - 17.3.1 全设备 · 无根 / 隐根</p>

点击控制中心模块时，模块会像果冻一样先被压扁，松手后再 Q 弹地回弹几下。
连接开关、音乐、亮度、音量、专注模式、手电筒、相机等各种模块都适用，
第三方控制中心模块也能弹。

## 功能

- 按下时压扁、松手时果冻回弹，横竖方向反相抖动，带一点点旋转，手感很 Q
- 大模块自动减小弹跳幅度，小按钮弹得更明显，不会变形过头
- 长按展开模块时自动收住动画，不干扰系统展开
- 拖动关闭控制中心时不会误弹
- 设置里可调节：启用开关、弹跳力度、回弹速度、轻触震动反馈、亮度/音量滑杆是否弹跳
- 修改设置立即生效，无需注销

## 兼容性

| 项目 | 说明 |
| --- | --- |
| 系统 | iOS / iPadOS 15.0 - 17.3.1 |
| 设备 | 全设备（arm64 + arm64e） |
| 越狱 | 无根（rootless，`iphoneos-arm64`）/ 隐根（roothide，`iphoneos-arm64e`） |
| 依赖 | MobileSubstrate（或兼容注入器）、PreferenceLoader |

## 安装

到 [Releases](../../releases) 下载对应安装包，用 Sileo / Zebra / Filza 安装：

- 无根越狱（如 Dopamine、palera1n rootless）：`CCJellyBounce-1.0.3-rootless.deb`
- 隐根越狱（如 roothide Dopamine、Bootstrap）：`CCJellyBounce-1.0.3-roothide.deb`

装好后打开「设置 → 控制中心果冻弹跳」即可调节，头像就是上面这颗小果冻。

## 自己编译

需要 [roothide/theos](https://github.com/roothide/theos)（隐根打包必需，
无根也能用它）和 iPhoneOS 16.5 SDK，部署目标 iOS 15.0：

```sh
export THEOS=~/theos
python3 assets/generate_icon.py   # 生成果冻头像（需要 Pillow）
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```

推送到 `main` 分支后，GitHub Actions 也会自动打包两个 deb 并发布到 Releases。

## 原理

不逐个 Hook 私有类，而是在 SpringBoard 里监听触摸，向上找到最内层的
控制中心元素（圆按钮 / 开关模块 / 菜单项 / 滑杆 / 整个模块），
在它的图层上播放压扁-回弹动画。不修改视图本身的 transform，
所以系统的高亮和展开动画不受影响，跨 iOS 15 - 17.3.1 都稳定。

## License

MIT © Pgg
