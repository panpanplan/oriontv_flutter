/**
 * OrionTV 图标生成脚本。
 *
 * 从 SVG 母版派生六个平台的全部图标资源：
 * - iOS     : 方形、无透明通道、无圆角（系统自行裁切）
 * - macOS   : 圆角矩形（约 22.37% 圆角）、四周留白符合 macOS 图标规范
 * - Android : 各密度 mipmap + 自适应图标前景层（108dp，安全区 66dp）
 * - Web     : favicon / PWA 图标 / maskable（内容缩进安全区）
 *
 * 用法：node gen_icons.js
 */
const fs = require('fs');
const path = require('path');

// sharp 需要从 npx 缓存中解析；用法：
//   npm i -g sharp && node gen_icons.js
// 或指定已安装路径：SHARP_PATH=/path/to/sharp node gen_icons.js
const sharp = require(process.env.SHARP_PATH || 'sharp');

const ROOT = path.resolve(__dirname, '../..');
const MASTER = path.join(__dirname, 'icon_master.svg');

/** 读取 SVG 母版为 buffer（按目标像素密度渲染，保证放大后依然锐利）。 */
function renderSvg(size) {
  return sharp(MASTER, { density: (size / 1024) * 72 * 4 }).resize(size, size);
}

/** iOS：方形、无透明。 */
async function genIos() {
  const dir = path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
  const list = [
    ['Icon-App-20x20@1x.png', 20], ['Icon-App-20x20@2x.png', 40],
    ['Icon-App-20x20@3x.png', 60],
    ['Icon-App-29x29@1x.png', 29], ['Icon-App-29x29@2x.png', 58],
    ['Icon-App-29x29@3x.png', 87],
    ['Icon-App-40x40@1x.png', 40], ['Icon-App-40x40@2x.png', 80],
    ['Icon-App-40x40@3x.png', 120],
    ['Icon-App-60x60@2x.png', 120], ['Icon-App-60x60@3x.png', 180],
    ['Icon-App-76x76@1x.png', 76], ['Icon-App-76x76@2x.png', 152],
    ['Icon-App-83.5x83.5@2x.png', 167],
    ['Icon-App-1024x1024@1x.png', 1024],
  ];
  for (const [name, size] of list) {
    await renderSvg(size).flatten({ background: '#0B0F14' }).png().toFile(path.join(dir, name));
  }
  console.log(`iOS: ${list.length} 个图标`);
}

/**
 * macOS：圆角矩形 + 留白。
 *
 * Apple 规范要求图标内容占画布约 80%，四周留白，
 * 圆角约为边长的 22.37%（对应 macOS Big Sur 之后的圆角矩形观感）。
 */
async function genMacos() {
  const dir = path.join(ROOT, 'macos/Runner/Assets.xcassets/AppIcon.appiconset');
  const sizes = [16, 32, 64, 128, 256, 512, 1024];

  // 圆角蒙版：macOS 图标外轮廓
  const mask = (px, radius) => Buffer.from(
    `<svg width="${px}" height="${px}" xmlns="http://www.w3.org/2000/svg">` +
    `<rect width="${px}" height="${px}" rx="${radius}" ry="${radius}" fill="#fff"/></svg>`
  );

  for (const px of sizes) {
    // 内容占 80%，四周留白 10%
    const inner = Math.round(px * 0.8);
    const radius = Math.round(inner * 0.2237);

    const body = await sharp(MASTER, { density: 300 })
      .resize(inner, inner)
      .png()
      .toBuffer();

    const rounded = await sharp(body)
      .composite([{ input: await mask(inner, radius), blend: 'dest-in' }])
      .png()
      .toBuffer();

    await sharp({
      create: { width: px, height: px, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
    })
      .composite([{ input: rounded, top: Math.round(px * 0.1), left: Math.round(px * 0.1) }])
      .png()
      .toFile(path.join(dir, `app_icon_${px}.png`));
  }
  console.log(`macOS: ${sizes.length} 个图标`);
}

/**
 * Android：mipmap 各密度 + 自适应图标前景层。
 *
 * 自适应图标（Adaptive Icon）由「背景层 + 前景层」组成，
 * 前景层的可见安全区是中心 66/108，图形须留出安全边距。
 */
async function genAndroid() {
  const res = path.join(ROOT, 'android/app/src/main/res');
  const mipmaps = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 };

  for (const [dpi, px] of Object.entries(mipmaps)) {
    const dir = path.join(res, `mipmap-${dpi}`);
    await renderSvg(px).flatten({ background: '#0B0F14' }).png().toFile(path.join(dir, 'ic_launcher.png'));
  }
  console.log(`Android: ${Object.keys(mipmaps).length} 个 mipmap 图标`);

  // 自适应图标前景层：必须是透明背景，只保留播放键与星带。
  // 直接复用母版会把深空底色一并带进来，与背景层叠加后出现方框边界。
  for (const [dpi, px] of Object.entries({ mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 })) {
    const dir = path.join(res, `drawable-${dpi}`);
    fs.mkdirSync(dir, { recursive: true });

    // 从母版中剥掉背景矩形，只留前景元素
    const svg = fs.readFileSync(MASTER, 'utf8')
      // 去掉背景 rect（背景层由 @color/ic_launcher_background 提供）
      .replace(/<rect width="1024" height="1024" fill="url\(#bg\)"\/>/, '')
      // 星尘在深空底上几乎不可见，前景层里去掉，避免留下半透明噪点
      .replace(/<g fill="#DDE8F5">[\s\S]*?<\/g>/, '');

    // 内容缩至安全区（中心 66/108 ≈ 61%）
    const inner = Math.round(px * 0.61);
    const body = await sharp(Buffer.from(svg), { density: 300 })
      .resize(inner, inner)
      .png()
      .toBuffer();

    await sharp({
      create: { width: px, height: px, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
    })
      .composite([{ input: body, top: Math.round((px - inner) / 2), left: Math.round((px - inner) / 2) }])
      .png()
      .toFile(path.join(dir, 'ic_launcher_foreground.png'));
  }
  console.log('Android: 自适应图标前景层');
}

/** Web：favicon、PWA 图标、maskable 图标。 */
async function genWeb() {
  const icons = path.join(ROOT, 'web/icons');
  for (const px of [192, 512]) {
    await renderSvg(px).flatten({ background: '#0B0F14' }).png().toFile(path.join(icons, `Icon-${px}.png`));
  }

  // maskable：内容须缩进中心 80% 安全区（四周各留 10%）
  for (const px of [192, 512]) {
    const inner = Math.round(px * 0.8);
    const body = await sharp(MASTER, { density: 300 }).resize(inner, inner).png().toBuffer();
    await sharp({
      create: { width: px, height: px, channels: 4, background: { r: 11, g: 15, b: 20, alpha: 1 } },
    })
      .composite([{ input: body, top: Math.round((px - inner) / 2), left: Math.round((px - inner) / 2) }])
      .png()
      .toFile(path.join(icons, `Icon-maskable-${px}.png`));
  }

  await renderSvg(32).flatten({ background: '#0B0F14' }).png().toFile(path.join(ROOT, 'web/favicon.png'));
  console.log('Web: favicon + 4 个 PWA 图标');
}

/** 应用内素材与 TV banner。 */
async function genAssets() {
  await renderSvg(512).flatten({ background: '#0B0F14' }).png()
    .toFile(path.join(ROOT, 'assets/images/icon.png'));
  console.log('assets: assets/images/icon.png');
}

/** Android TV 启动器横幅（320x180，横版构图）。 */
async function genTvBanner() {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="320" height="180" viewBox="0 0 320 180">
  <defs>
    <radialGradient id="bg" cx="50%" cy="40%" r="75%">
      <stop offset="0%" stop-color="#22303F"/><stop offset="52%" stop-color="#131A23"/>
      <stop offset="100%" stop-color="#070A0E"/>
    </radialGradient>
    <linearGradient id="play" x1="15%" y1="0%" x2="85%" y2="100%">
      <stop offset="0%" stop-color="#12E888"/><stop offset="50%" stop-color="#00BB5E"/>
      <stop offset="100%" stop-color="#008C44"/>
    </linearGradient>
    <filter id="glow" x="-35%" y="-35%" width="170%" height="170%">
      <feGaussianBlur stdDeviation="7" result="b"/>
      <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
    </filter>
    <filter id="sg" x="-150%" y="-150%" width="400%" height="400%">
      <feGaussianBlur stdDeviation="3" result="b"/>
      <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
    </filter>
  </defs>
  <rect width="320" height="180" fill="url(#bg)"/>
  <g fill="#DDE8F5">
    <circle cx="40" cy="32" r="1.6" opacity="0.35"/><circle cx="286" cy="40" r="1.4" opacity="0.3"/>
    <circle cx="272" cy="140" r="1.5" opacity="0.26"/><circle cx="56" cy="150" r="1.4" opacity="0.22"/>
    <circle cx="150" cy="24" r="1.3" opacity="0.24"/>
  </g>
  <g>
    <line x1="196" y1="126" x2="248" y2="86" stroke="#C2D6EA" stroke-opacity="0.55" stroke-width="2.4" stroke-linecap="round"/>
    <circle cx="196" cy="126" r="6" fill="#C2D6EA" opacity="0.95" filter="url(#sg)"/>
    <circle cx="222" cy="106" r="8.5" fill="#EDF4FC" filter="url(#sg)"/>
    <circle cx="248" cy="86" r="6" fill="#C2D6EA" opacity="0.95" filter="url(#sg)"/>
  </g>
  <g filter="url(#glow)">
    <path d="M 108 52 Q 108 42 120 47 L 186 82 Q 196 87 186 92 L 120 127 Q 108 132 108 122 Z" fill="url(#play)"/>
  </g>
</svg>`;
  await sharp(Buffer.from(svg), { density: 300 })
    .png()
    .toFile(path.join(ROOT, 'android/app/src/main/res/drawable-xhdpi/tv_banner.png'));
  console.log('Android TV: tv_banner.png');
}

(async () => {
  await genIos();
  await genMacos();
  await genAndroid();
  await genWeb();
  await genAssets();
  await genTvBanner();
  console.log('全部图标生成完成');
})().catch((e) => {
  console.error('生成失败:', e);
  process.exit(1);
});
