#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
将毕业论文 Markdown 转为 Word，格式参照《新疆财经大学信息管理学院本科毕业论文（设计）写作与排版打印规范》。
依赖：pip install python-docx
"""

import re
import os
from pathlib import Path

from docx import Document
from docx.shared import Pt, Cm, Twips
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_LINE_SPACING, WD_BREAK
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
PT_WUHAO_TABLE = 10.5   # 表内五号（规范：表内中文宋体五号、数字英文 Times New Roman 五号）

# 《新疆财经大学信息管理学院本科毕业论文（设计）写作与排版打印规范》
# 页边距：左右 2.5cm、上下 2.8cm；页眉边距 2.3cm、页脚边距 1.8cm
# 摘要：标题黑体三号，正文宋体四号，关键词黑体四号，行间距固定 22 磅
# 正文：一级标题黑体四号居中、段后 0.5 行；二级黑体四号左对齐、段前段后 0.5 行；三级宋体四号加粗、段前段后 0.5 行；正文宋体四号、单倍行距、首行缩进 2 字符；英文与数字 Times New Roman
FONT_SONG = "SimSun"
FONT_HEI = "SimHei"
FONT_TNR = "Times New Roman"
PT_SANHAO = 16            # 三号（摘要/Abstract 标题）
PT_SIHAO = 14             # 四号（正文、各级标题）
PT_WUHAO = 10.5           # 五号（页眉页码）

# 正文首行缩进 2 字符（四号约 14pt，2 字≈28pt）
FIRST_LINE_INDENT = Pt(28)
# 段前段后 0.5 行
SPACING_HALF_LINE = Pt(6)
# 固定行距 22 磅（摘要、Abstract、目录用）
LINE_SPACING_22PT = 22


def set_run_font_east_asia(run, font_name):
    """设置 run 的东亚字体（中文字体），便于 WPS/Word 正确显示中文"""
    run.font.name = font_name
    try:
        r = run._element
        rPr = r.get_or_add_rPr()
        rFonts = rPr.get_or_add_rFonts()
        rFonts.set(qn("w:eastAsia"), font_name)
    except Exception:
        pass


def apply_abstract_title_style(paragraph, is_english=False):
    """摘要/Abstract 标题：黑体三号（中文）或 Times New Roman 三号（英文），固定行距 22 磅"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(6)
    pf.line_spacing_rule = WD_LINE_SPACING.EXACTLY
    pf.line_spacing = Pt(LINE_SPACING_22PT)
    pf.first_line_indent = Pt(0)
    font = FONT_TNR if is_english else FONT_HEI
    for run in paragraph.runs:
        run.font.size = Pt(PT_SANHAO)
        run.font.bold = True
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, font)


def apply_abstract_body_style(paragraph, is_english=False):
    """摘要正文：宋体四号（中文）/Times New Roman 四号（英文），固定行距 22 磅，首行不缩进"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.line_spacing_rule = WD_LINE_SPACING.EXACTLY
    pf.line_spacing = Pt(LINE_SPACING_22PT)
    pf.first_line_indent = Pt(0)
    font = FONT_TNR if is_english else FONT_SONG
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = False
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, font)


def apply_keywords_style(paragraph, is_english=False):
    """关键词/Keywords：黑体四号，固定行距 22 磅（规范：关键词为黑体四号，用；分隔）"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.LEFT
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.line_spacing_rule = WD_LINE_SPACING.EXACTLY
    pf.line_spacing = Pt(LINE_SPACING_22PT)
    pf.first_line_indent = Pt(0)
    font = FONT_HEI if not is_english else FONT_TNR  # 英文 Keywords 用 TNR
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = True
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, font)


def set_paragraph_outline_level(paragraph, level):
    """设置段落大纲级别，供目录域 TOC 识别（0=章，1=节，2=目）"""
    pPr = paragraph._p.get_or_add_pPr()
    outline = OxmlElement("w:outlineLvl")
    outline.set(qn("w:val"), str(level))
    pPr.append(outline)


def apply_heading1_style(paragraph):
    """一级标题（章）：黑体四号，居中，单倍行距，段后 0.5 行"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = SPACING_HALF_LINE
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = True
        set_run_font_east_asia(run, FONT_HEI)
    set_paragraph_outline_level(paragraph, 0)


def apply_heading2_style(paragraph):
    """二级标题（节）：黑体四号，左对齐，单倍行距，段前段后0.5行"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.LEFT
    pf = paragraph.paragraph_format
    pf.space_before = SPACING_HALF_LINE
    pf.space_after = SPACING_HALF_LINE
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = True
        set_run_font_east_asia(run, FONT_HEI)
    set_paragraph_outline_level(paragraph, 1)


def apply_heading3_style(paragraph):
    """三级标题（目）：宋体四号加粗，左对齐，单倍行距，段前段后0.5行"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.LEFT
    pf = paragraph.paragraph_format
    pf.space_before = SPACING_HALF_LINE
    pf.space_after = SPACING_HALF_LINE
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = True
        set_run_font_east_asia(run, FONT_SONG)
    set_paragraph_outline_level(paragraph, 2)


def apply_body_style(paragraph, first_line_indent=True):
    """正文：中文宋体、西文与数字 Times New Roman，四号，单倍行距，首行缩进 2 字符，两端对齐"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.line_spacing = 1.0
    pf.first_line_indent = FIRST_LINE_INDENT if first_line_indent else Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = False
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, FONT_SONG)


def apply_ref_style(paragraph):
    """参考文献条目：宋体四号，单倍行距，序号左顶格（与学校规范一致）"""
    pf = paragraph.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    pf.left_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = False
        set_run_font_east_asia(run, FONT_SONG)


def parse_inline_bold(text):
    """简单解析 **xxx** 为 (text, bold_flag) 列表，用于拆成多个 run"""
    parts = []
    rest = text
    while rest:
        m = re.match(r"^\*\*(.+?)\*\*(.*)$", rest, re.DOTALL)
        if m:
            if m.group(1):
                parts.append((m.group(1), True))
            rest = m.group(2)
            continue
        m2 = re.match(r"^([^*]+)(.*)$", rest, re.DOTALL)
        if m2:
            if m2.group(1):
                parts.append((m2.group(1), False))
            rest = m2.group(2)
            continue
        parts.append((rest, False))
        break
    return parts


def add_paragraph_with_inline(doc, text, style="body", is_abstract=False, is_english_abstract=False):
    """添加一段落，支持 **粗体**；style 为 body 或 abstract/keywords。"""
    text = text.strip()
    if not text:
        return
    parts = parse_inline_bold(text)
    p = doc.add_paragraph()
    for seg, bold in parts:
        run = p.add_run(seg)
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = bold
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, FONT_SONG)
    if is_abstract:
        apply_abstract_body_style(p, is_english=is_english_abstract)
    elif style == "keywords":
        apply_keywords_style(p, is_english=is_english_abstract)
    else:
        apply_body_style(p)


def apply_figure_caption_style(paragraph):
    """图题：图序及图名置于图下，宋体四号，居中（规范：图序及图名居中置于图的下方）"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
    pf = paragraph.paragraph_format
    pf.space_before = Pt(3)
    pf.space_after = Pt(6)
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = False
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, FONT_SONG)


def add_section_break_next_page(doc):
    """在当前位置插入分节符（下一页），便于从第一章起单独设置页眉与页码。"""
    p = doc.add_paragraph()
    pPr = p._p.get_or_add_pPr()
    sectPr = OxmlElement("w:sectPr")
    sectType = OxmlElement("w:type")
    sectType.set(qn("w:val"), "nextPage")
    sectPr.append(sectType)
    pPr.append(sectPr)


def add_toc_paragraph(doc):
    """插入目录标题与 TOC 域，打开 Word/WPS 后更新域即可显示目录。"""
    p_title = doc.add_paragraph("目录")
    p_title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    for run in p_title.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = True
        set_run_font_east_asia(run, FONT_HEI)
    p_title.paragraph_format.space_after = Pt(6)
    # TOC 域：\o "1-3" 表示大纲级别 1～3，\h 超链接，\z 隐藏页码与制表符，\u 使用大纲级别
    p_toc = doc.add_paragraph()
    run = p_toc.add_run()
    r = run._r
    for tag, val in (
        ("w:fldChar", "begin"),
        ("w:instrText", ' TOC \\o "1-3" \\h \\z \\u '),
        ("w:fldChar", "separate"),
        ("w:fldChar", "end"),
    ):
        elem = OxmlElement(tag)
        if tag == "w:fldChar":
            elem.set(qn("w:fldCharType"), val)
        elif tag == "w:instrText":
            elem.set(qn("xml:space"), "preserve")
            elem.text = val
        r.append(elem)


def add_page_number_to_footer(section, font_name=FONT_SONG):
    """在节 footer 中插入 PAGE 域（五号、居中）。"""
    footer = section.footer
    if footer.paragraphs:
        fp = footer.paragraphs[0]
        fp.clear()
    else:
        fp = footer.add_paragraph()
    fp.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = fp.add_run()
    run.font.size = Pt(PT_WUHAO_TABLE)
    set_run_font_east_asia(run, font_name)
    r = run._r
    for tag, val in (
        ("w:fldChar", "begin"),
        ("w:instrText", " PAGE "),
        ("w:fldChar", "separate"),
        ("w:fldChar", "end"),
    ):
        elem = OxmlElement(tag)
        if tag == "w:fldChar":
            elem.set(qn("w:fldCharType"), val)
        elif tag == "w:instrText":
            elem.set(qn("xml:space"), "preserve")
            elem.text = val
        r.append(elem)


def set_section_page_number_start(section, start=1):
    """设置节的页码起始值。"""
    sectPr = section._sectPr
    pgNumType = sectPr.find(qn("w:pgNumType"))
    if pgNumType is None:
        pgNumType = OxmlElement("w:pgNumType")
        sectPr.append(pgNumType)
    pgNumType.set(qn("w:start"), str(start))


def set_section_even_header(section, text, font_name=FONT_SONG):
    """设置节的偶数页页眉（双页为论文题目），宋体五号居中。需文档已开启奇偶页不同。"""
    try:
        even_header = section.even_page_header
    except Exception:
        return
    p = even_header.paragraphs[0] if even_header.paragraphs else even_header.add_paragraph()
    p.clear()
    p.add_run(text)
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    for run in p.runs:
        run.font.size = Pt(PT_WUHAO)
        set_run_font_east_asia(run, font_name)


def apply_three_line_table(table):
    """三线表：仅保留顶线、底线、表头行底线。"""
    tbl = table._tbl
    tblPr = tbl.tblPr
    if tblPr is None:
        tblPr = OxmlElement("w:tblPr")
        tbl.insert(0, tblPr)
    borders = tblPr.find(qn("w:tblBorders"))
    if borders is None:
        borders = OxmlElement("w:tblBorders")
        tblPr.append(borders)
    single = {"sz": "4", "val": "single", "color": "000000"}
    none = {"sz": "0", "val": "none"}
    for edge, kwargs in (
        ("w:top", single),
        ("w:bottom", single),
        ("w:left", none),
        ("w:right", none),
        ("w:insideH", none),
        ("w:insideV", none),
    ):
        el = borders.find(qn(edge))
        if el is None:
            el = OxmlElement(edge)
            borders.append(el)
        for k, v in kwargs.items():
            el.set(qn("w:" + k), str(v))
    # 表头行下边线：对第一行单元格设 bottom
    for cell in table.rows[0].cells:
        tc = cell._tc
        tcPr = tc.get_or_add_tcPr()
        tcBorders = tcPr.find(qn("w:tcBorders"))
        if tcBorders is None:
            tcBorders = OxmlElement("w:tcBorders")
            tcPr.append(tcBorders)
        for edge, kwargs in (("w:bottom", single),):
            el = tcBorders.find(qn(edge))
            if el is None:
                el = OxmlElement(edge)
                tcBorders.append(el)
            for k, v in kwargs.items():
                el.set(qn("w:" + k), str(v))


def apply_table_caption_style(paragraph):
    """表题：表序及表名置于表上方，宋体四号，居中（规范：表序与表名之间空两格）"""
    paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
    pf = paragraph.paragraph_format
    pf.space_before = Pt(6)
    pf.space_after = Pt(3)
    pf.line_spacing = 1.0
    pf.first_line_indent = Pt(0)
    for run in paragraph.runs:
        run.font.size = Pt(PT_SIHAO)
        run.font.bold = False
        run.font.name = FONT_TNR
        set_run_font_east_asia(run, FONT_SONG)


def md_to_docx(md_path: str, out_path: str):
    with open(md_path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    doc = Document()
    # 启用奇偶页眉不同，以便第二节双页显示论文题目
    try:
        doc.settings.odd_and_even_pages_header_footer = True
    except Exception:
        pass
    # 新疆财经大学规范：页边距左右 2.5cm、上下 2.8cm；页眉边距 2.3cm、页脚边距 1.8cm
    for section in doc.sections:
        section.top_margin = Cm(2.8)
        section.bottom_margin = Cm(2.8)
        section.left_margin = Cm(2.5)
        section.right_margin = Cm(2.5)
        section.page_width = Cm(21.0)
        section.page_height = Cm(29.7)
        try:
            section.header_distance = Cm(2.3)
            section.footer_distance = Cm(1.8)
        except Exception:
            pass

    i = 0
    in_ref_section = False
    in_zh_abstract = False
    in_en_abstract = False
    thesis_title = "基于统一账号的浮生系列多应用设计与实现"  # 用于双页页眉，与 md 中 # 标题一致

    while i < len(lines):
        line = lines[i]
        raw = line.rstrip("\n\r")
        stripped = line.strip()

        # 跳过分隔线
        if stripped in ("---", "***", "___"):
            i += 1
            continue

        # 二级标题 ## （章、摘要、参考文献、致谢等）
        if stripped.startswith("## "):
            title = stripped[3:].strip()
            if title == "摘要":
                in_zh_abstract = True
                in_en_abstract = False
                p = doc.add_paragraph(title)
                apply_abstract_title_style(p, is_english=False)
                i += 1
                continue
            if title == "Abstract":
                in_zh_abstract = False
                in_en_abstract = True
                p = doc.add_paragraph(title)
                apply_abstract_title_style(p, is_english=True)
                i += 1
                continue
            in_zh_abstract = False
            in_en_abstract = False
            if "参考文献" in title:
                in_ref_section = True
            elif in_ref_section:
                in_ref_section = False
            # 规范：目录在正文前、单独起页；页眉与页码从第一章开始。在「第一章 绪论」前：分页 + 目录 + 分节
            if title.strip().startswith("第一章"):
                p_break = doc.add_paragraph()
                p_break.add_run().add_break(WD_BREAK.PAGE)
                add_toc_paragraph(doc)
                add_section_break_next_page(doc)
            # 规范：各章标题一般单独起页。第二章起在章标题前插入分页符
            if title.strip().startswith(("第二章", "第三章", "第四章", "第五章", "第六章", "第七章")):
                p_break = doc.add_paragraph()
                p_break.add_run().add_break(WD_BREAK.PAGE)
            p = doc.add_paragraph(title)
            apply_heading1_style(p)
            i += 1
            continue

        # 参考文献段落：每条单独成段，序号左顶格，不与其他行合并
        if in_ref_section and stripped and re.match(r"^\[\d+\]", stripped):
            p = doc.add_paragraph()
            for seg, bold in parse_inline_bold(stripped):
                run = p.add_run(seg)
                run.font.size = Pt(PT_SIHAO)
                run.font.bold = bold
                set_run_font_east_asia(run, FONT_SONG)
            apply_ref_style(p)
            i += 1
            continue

        # 四级标题 ####
        if stripped.startswith("#### "):
            title = stripped[5:].strip()
            p = doc.add_paragraph(title)
            apply_heading3_style(p)
            i += 1
            continue

        # 三级标题 ###
        if stripped.startswith("### "):
            title = stripped[4:].strip()
            p = doc.add_paragraph(title)
            apply_heading2_style(p)
            i += 1
            continue

        # 一级标题 #（仅用于文档标题，若存在）
        if stripped.startswith("# ") and not stripped.startswith("## "):
            title = stripped[2:].strip()
            p = doc.add_paragraph(title)
            apply_heading1_style(p)
            i += 1
            continue

        # 引用块 > 当作正文
        if stripped.startswith("> "):
            text = stripped[2:].replace("**", "").strip()
            if text:
                add_paragraph_with_inline(doc, text)
            i += 1
            continue

        # 空行：不插入空段（避免过多空行），仅跳过
        if not stripped:
            i += 1
            continue

        # 列表行 - 或 * 开头：保持为正文，摘要区内用摘要正文样式
        if re.match(r"^[\s]*[-*]\s+", stripped) or re.match(r"^[\s]*\d+\.\s+", stripped):
            if in_zh_abstract or in_en_abstract:
                add_paragraph_with_inline(doc, stripped, is_abstract=True, is_english_abstract=in_en_abstract)
            else:
                add_paragraph_with_inline(doc, stripped)
            i += 1
            continue

        # 图片：![alt](path)
        img_match = re.match(r"^!\[([^\]]*)\]\(([^)]+)\)\s*$", stripped)
        if img_match:
            img_path = Path(md_path).parent / img_match.group(2).strip()
            if img_path.exists():
                try:
                    p = doc.add_paragraph()
                    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                    run = p.add_run()
                    run.add_picture(str(img_path), width=Cm(14))
                except Exception:
                    add_paragraph_with_inline(doc, img_match.group(1) or "[图片]")
            i += 1
            continue

        # 图题（图名在图下，规范要求）：单行 "图 4-0 xxx" 形式，居中
        if re.match(r"^图 \d+-\d+\s+.+", stripped):
            p = doc.add_paragraph(stripped)
            apply_figure_caption_style(p)
            i += 1
            continue

        # 关键词行（摘要区内）
        if (in_zh_abstract and stripped.startswith("**关键词**")) or (in_en_abstract and (stripped.startswith("**Keywords**") or stripped.startswith("**Key words**"))):
            p = doc.add_paragraph()
            for seg, bold in parse_inline_bold(stripped):
                run = p.add_run(seg)
                run.font.size = Pt(PT_SIHAO)
                run.font.bold = bold
                run.font.name = FONT_TNR
                set_run_font_east_asia(run, FONT_HEI if not in_en_abstract else FONT_TNR)
            apply_keywords_style(p, is_english=in_en_abstract)
            i += 1
            continue

        # 表题 + 表格：**表 6-1 xxx** 后接（可有空行）Markdown 表格，表序与表名之间空两格，表题置于表上方居中
        table_cap = re.match(r"^\*\*表\s+(\d+[-]\d+)\s+(.+?)\*\*\s*$", stripped)
        if table_cap:
            cap_num, cap_title = table_cap.group(1), table_cap.group(2).strip()
            cap_text = f"表 {cap_num}  {cap_title}"  # 表序与表名之间空两格
            p_cap = doc.add_paragraph(cap_text)
            apply_table_caption_style(p_cap)
            i += 1
            while i < len(lines) and not lines[i].strip():
                i += 1
            table_lines = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                table_lines.append(lines[i].strip())
                i += 1
            if table_lines:
                rows = []
                for tl in table_lines:
                    cells = [c.strip() for c in tl.split("|")[1:-1]]
                    if cells:
                        rows.append(cells)
                if len(rows) >= 2 and rows[1] and all(re.match(r"^[-:]+$", str(c)) for c in rows[1]):
                    header, rows = rows[0], rows[2:]
                else:
                    header, rows = rows[0], rows[1:]
                ncols = len(header)
                table = doc.add_table(rows=1 + len(rows), cols=ncols)
                table.style = "Table Grid"
                for c, cell in enumerate(header):
                    table.rows[0].cells[c].text = cell
                for r, row in enumerate(rows):
                    for c in range(min(len(row), ncols)):
                        table.rows[r + 1].cells[c].text = row[c] if c < len(row) else ""
                # 规范：三线表（顶线、底线、栏目线），表内中文宋体五号、数字英文 Times New Roman 五号
                for row in table.rows:
                    for cell in row.cells:
                        for par in cell.paragraphs:
                            par.paragraph_format.space_before = Pt(0)
                            par.paragraph_format.space_after = Pt(0)
                            for run in par.runs:
                                run.font.size = Pt(PT_WUHAO_TABLE)
                                run.font.name = FONT_TNR
                                set_run_font_east_asia(run, FONT_SONG)
                # 规范：三线表（顶线、底线、表头行底线）
                if cap_num == "6-1":
                    apply_three_line_table(table)
            continue

        # 普通段落：合并到下一行直到遇到空行或标题
        para_lines = [stripped]
        i += 1
        while i < len(lines):
            next_line = lines[i]
            next_stripped = next_line.strip()
            if not next_stripped:
                i += 1
                break
            if next_stripped.startswith("#") or next_stripped.startswith(">"):
                break
            if re.match(r"^!\[.*\]\(.*\)\s*$", next_stripped):
                break
            if re.match(r"^\*\*表\s+\d+[-]\d+", next_stripped):
                break
            if re.match(r"^[\s]*[-*]\s+", next_stripped) or re.match(r"^[\s]*\d+\.\s+", next_stripped):
                break
            if next_stripped.startswith("|"):
                break
            para_lines.append(next_stripped)
            i += 1
        text = "".join(para_lines)
        if in_zh_abstract or in_en_abstract:
            add_paragraph_with_inline(doc, text, is_abstract=True, is_english_abstract=in_en_abstract)
        else:
            add_paragraph_with_inline(doc, text)

    # 页眉与页码：第一节（摘要等）仅设页眉；第二节（正文）奇偶页眉 + 页码从 1 起、五号居中
    thesis_title = "基于统一账号的浮生系列多应用设计与实现"
    for idx, section in enumerate(doc.sections):
        header = section.header
        p = header.paragraphs[0] if header.paragraphs else header.add_paragraph()
        p.clear()
        p.add_run("新疆财经大学本科毕业论文")
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        for run in p.runs:
            run.font.size = Pt(PT_WUHAO)
            set_run_font_east_asia(run, FONT_SONG)
        if idx == 0:
            # 第一节：不编页码（或可不设页脚）
            footer = section.footer
            if footer.paragraphs:
                fp = footer.paragraphs[0]
                fp.clear()
            else:
                fp = footer.add_paragraph()
        else:
            # 第二节起：页码从 1 起、五号居中；奇偶页眉（双页为论文题目）
            set_section_page_number_start(section, 1)
            add_page_number_to_footer(section)
            set_section_even_header(section, thesis_title)
    doc.save(out_path)
    print(f"已生成：{out_path}")


def main():
    base = Path(__file__).resolve().parent.parent
    md_path = base / "毕业论文-浮生系列设计与实现-初稿.md"
    out_path = base / "毕业论文-浮生系列设计与实现-初稿.docx"
    if not md_path.exists():
        print(f"未找到：{md_path}")
        return 1
    md_to_docx(str(md_path), str(out_path))
    return 0


if __name__ == "__main__":
    exit(main())
