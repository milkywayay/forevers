#!/usr/bin/env python3
"""
生成 forevers 应用图标
创建一个简单的文字图标，使用应用主题色
"""

from PIL import Image, ImageDraw, ImageFont
import os

# 图标尺寸列表（iOS 需要的所有尺寸）
ICON_SIZES = [
    (20, 2, 40),   # 20x20 @2x
    (20, 3, 60),   # 20x20 @3x
    (29, 1, 29),   # 29x29 @1x
    (29, 2, 58),   # 29x29 @2x
    (29, 3, 87),   # 29x29 @3x
    (40, 1, 40),   # 40x40 @1x
    (40, 2, 80),   # 40x40 @2x
    (40, 3, 120),  # 40x40 @3x
    (60, 2, 120),  # 60x60 @2x
    (60, 3, 180),  # 60x60 @3x
    (76, 1, 76),   # 76x76 @1x
    (76, 2, 152),  # 76x76 @2x
    (83.5, 2, 167), # 83.5x83.5 @2x
    (1024, 1, 1024), # App Store
]

# forevers 主题色（紫色，与应用主题一致）
THEME_COLOR = (107, 70, 193)  # #6B46C1
TEXT_COLOR = (255, 255, 255)  # 白色文字

def create_icon(size, output_path):
    """创建指定尺寸的图标"""
    # 创建图像
    img = Image.new('RGB', (size, size), THEME_COLOR)
    draw = ImageDraw.Draw(img)
    
    # 根据尺寸选择文字大小
    if size >= 1024:
        text = "forevers"
        font_size = int(size * 0.25)
    elif size >= 180:
        text = "forevers"
        font_size = int(size * 0.3)
    elif size >= 120:
        text = "forevers"
        font_size = int(size * 0.35)
    elif size >= 80:
        text = "forevers"
        font_size = int(size * 0.4)
    elif size >= 60:
        text = "F"
        font_size = int(size * 0.6)
    else:
        text = "F"
        font_size = int(size * 0.7)
    
    # 尝试使用系统字体
    try:
        # macOS 系统字体
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", font_size)
    except:
        try:
            font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", font_size)
        except:
            # 使用默认字体
            font = ImageFont.load_default()
    
    # 计算文字位置（居中）
    bbox = draw.textbbox((0, 0), text, font=font)
    text_width = bbox[2] - bbox[0]
    text_height = bbox[3] - bbox[1]
    x = (size - text_width) / 2
    y = (size - text_height) / 2 - bbox[1]
    
    # 绘制文字
    draw.text((x, y), text, fill=TEXT_COLOR, font=font)
    
    # 保存
    img.save(output_path, 'PNG', optimize=True)
    print(f"✅ 生成: {output_path} ({size}x{size})")

def main():
    output_dir = "AI-lovers/forevers/Assets.xcassets/AppIcon.appiconset"
    
    # 确保目录存在
    os.makedirs(output_dir, exist_ok=True)
    
    # 文件名映射（根据 Contents.json）
    filename_map = {
        40: "AppIcon-40.png",
        60: "AppIcon-60.png",
        29: "AppIcon-29.png",
        58: "AppIcon-58.png",
        87: "AppIcon-87.png",
        80: "AppIcon-80.png",
        120: "AppIcon-120.png",
        180: "AppIcon-180.png",
        76: "AppIcon-76.png",
        152: "AppIcon-152.png",
        167: "AppIcon-167.png",
        1024: "AppIcon-1024.png",
    }
    
    print("🎨 开始生成 forevers 图标...")
    print(f"📁 输出目录: {output_dir}")
    print()
    
    # 生成所有尺寸
    for base_size, scale, actual_size in ICON_SIZES:
        if actual_size in filename_map:
            output_path = os.path.join(output_dir, filename_map[actual_size])
            create_icon(actual_size, output_path)
    
    print()
    print("✅ 所有图标生成完成！")
    print(f"📁 图标位置: {output_dir}")

if __name__ == "__main__":
    main()
