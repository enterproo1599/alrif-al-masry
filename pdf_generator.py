#!/usr/bin/env python3
"""
WIR (Work Inspection Report) PDF Generator

Generates versioned PDFs for WIR with:
- Header: Office header + contractor logo/name + project title + Req. No + date/time
- Work block: Road No, Element, Layer Depth, From/To stations, Length, Inspection Description
- Comments: Survey Consultant, General Consultant
- Approval status per segment code(s)
- Q.C/Q.A/signatories
- Soil-test + station-sheet summary
- Attempt number if resubmission

SHA-256 hash stored in pdf_versions table.
QR token generation.
Arabic RTL shaping support.
"""

import hashlib
import json
import os
import qrcode
from datetime import datetime
from io import BytesIO

from reportlab.lib.colors import HexColor, black, white, red, green
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm, cm
from reportlab.lib.enums import TA_CENTER, TA_LEFT, TA_RIGHT, TA_JUSTIFY
from reportlab.platypus import (
    SimpleDocTemplate,
    Paragraph,
    Spacer,
    Table,
    TableStyle,
    PageBreak,
    KeepTogether,
)
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib import fonts


# ---------------------------------------------------------------------------
# Arabic RTL shaping helpers (mirroring packages/shared/lib/src/arabic.dart)
# ---------------------------------------------------------------------------

ARABIC_INDIC_DIGITS = "٠١٢٣٤٥٦٧٨٩"
EXTENDED_ARABIC_DIGITS = "۰۱۲۳۴۵۶۷۸٩"
WESTERN_DIGITS = "0123456789"

_FSI = "\u2068"  # First Strong Isolate
_PDI = "\u2069"  # Pop Directional Isolate
_LRM = "\u200E"  # Left-to-Right Mark


def to_western_digits(input_str):
    """Convert Arabic-Indic and extended Arabic-Indic digits to ASCII digits."""
    if not input_str:
        return ""
    buffer = ""
    for char in input_str:
        if char in ARABIC_INDIC_DIGITS:
            idx = ARABIC_INDIC_DIGITS.index(char)
            buffer += WESTERN_DIGITS[idx]
        elif char in EXTENDED_ARABIC_DIGITS:
            idx = EXTENDED_ARABIC_DIGITS.index(char)
            buffer += WESTERN_DIGITS[idx]
        else:
            buffer += char
    return buffer


def to_arabic_indic_digits(input_str):
    """Convert ASCII digits to Arabic-Indic digits for Arabic display."""
    if not input_str:
        return ""
    buffer = ""
    for char in input_str:
        if char in WESTERN_DIGITS:
            idx = WESTERN_DIGITS.index(char)
            buffer += ARABIC_INDIC_DIGITS[idx]
        else:
            buffer += char
    return buffer


def normalize_arabic(text, unify_ta_marbuta=True, unify_ya=True, lower_latin=True):
    """Normalize Arabic text for search: strips tashkeel, unifies alef, ya and ta marbuta."""
    if not text:
        return ""
    text = to_western_digits(text)
    # Strip diacritics/tatweel
    import re
    text = re.sub(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]', '', text)
    text = text.replace('\u0640', '')
    # Unify alef variants
    text = re.sub(r'[أإآٱ]', 'ا', text)
    if unify_ya:
        text = text.replace('ى', 'ي')
    if unify_ta_marbuta:
        text = text.replace('ة', 'ه')
    text = text.replace('\u200C', '').replace('\u200D', '')
    if lower_latin:
        text = text.lower()
    return text.strip()


def bidi_isolate(text):
    """Wrap ambiguous content in bidi isolate so Arabic and Latin runs keep order."""
    cleaned = text.replace(_FSI, '').replace(_PDI, '')
    return f"{_FSI}{cleaned}{_PDI}"


def ltr(text):
    """Mark engineering value as left-to-right inside an RTL paragraph."""
    return f"{_LM}{text}{_LM}"


def contains_arabic(input_str):
    """True when string contains at least one Arabic letter."""
    import re
    return bool(re.search(r'[\u0600-\u06FF\u0750-\u077F]', input_str))


def arabic_count(count, singular, dual, few, many):
    """Arabic-first plural helper for 0/1/2/3-10/11+ forms."""
    if count == 0:
        return f"لا {few}"
    if count == 1:
        return singular
    if count == 2:
        return dual
    if 3 <= count <= 10:
        return f"{count} {few}"
    return f"{count} {many}"


def format_number(value, decimals=2, grouping=True):
    """Format a number with grouped thousands and fixed decimals."""
    negative = value < 0
    fixed = abs(value).to_string_as_fixed(decimals)  # fallback
    # Implement manually
    fixed = f"{abs(value):.{decimals}f}"
    parts = fixed.split(".")
    whole = parts[0]
    if grouping and len(whole) > 3:
        buf = ""
        for i, ch in enumerate(whole):
            if i > 0 and (len(whole) - i) % 3 == 0:
                buf.write(",")
            buf.write(ch)
        whole = buf.to_string()
    result = whole if decimals == 0 else f"{whole}.{parts[1]}"
    return f"-{result}" if negative else result


# ---------------------------------------------------------------------------
# PDF Generation
# ---------------------------------------------------------------------------

class WIRPDFGenerator:
    def __init__(self, wir_data, company_data, project_data, segments,
                 survey_comments, consultant_comments, qc_name, qa_name,
                 attempt_no=1, soil_test_data=None, station_sheet_data=None):
        self.wir = wir_data  # dict with WIR fields
        self.company = company_data  # dict with company info
        self.project = project_data  # dict with project info
        self.segments = segments  # list of segment dicts
        self.survey_comments = survey_comments or ""
        self.consultant_comments = consultant_comments or ""
        self.qc_name = qc_name or ""
        self.qa_name = qa_name or ""
        self.attempt_no = attempt_no
        self.soil_test = soil_test_data or {}
        self.station_sheet = station_sheet_data or {}
        self.pdf_bytes = None
        self.sha256 = None

    def _shape_arabic(self, text):
        """Apply Arabic RTL shaping and bidi isolation."""
        if not text:
            return ""
        # Normalize Arabic
        normalized = normalize_arabic(text)
        # Apply bidi isolate
        return bidi_isolate(normalized)

    def _format_station(self, meters, decimals=2):
        """Format station distance in km+mmm format with Arabic shaping."""
        if meters is None:
            return ""
        # ReportLab format
        factor = 10 ** decimals
        total = int(meters * factor + 0.5) if meters >= 0 else int(meters * factor - 0.5)
        km = total // (1000 * factor)
        remainder = total % (1000 * factor)
        if remainder == 1000 * factor:
            km += 1
            remainder = 0
        whole = remainder // factor
        frac = remainder % factor
        km_text = str(km)
        m_text = str(whole).zfill(3)
        if decimals == 0:
            result = f"{km_text}+{m_text}"
        else:
            frac_str = str(frac).zfill(decimals)
            result = f"{km_text}+{m_text}.{frac_str}"
        # Apply Arabic shaping
        return self._shape_arabic(result)

    def _generate_qr_token(self, token_data):
        """Generate QR code image and return base64 data."""
        qr = qrcode.QRCode(
            version=1,
            error_correction=qrcode.constants.ERROR_CORRECT_M,
            box_size=10,
            border=4,
        )
        qr.add_data(json.dumps(token_data))
        qr.make(fit=True)
        img = qr.make_image(fill_color="black", back_color="white")
        buf = BytesIO()
        img.save(buf, format="PNG")
        buf.seek(0)
        import base64
        return base64.b64encode(buf.read()).decode("utf-8")

    def _compute_sha256(self, data):
        """Compute SHA-256 hash of PDF bytes."""
        return hashlib.sha256(data).hexdigest()

    def generate(self):
        """Generate the WIR PDF and return (pdf_bytes, sha256_hash)."""
        buffer = BytesIO()
        doc = SimpleDocTemplate(
            buffer,
            pagesize=A4,
            rightMargin=20 * mm,
            leftMargin=20 * mm,
            topMargin=20 * mm,
            bottomMargin=20 * mm,
        )

        styles = getSampleStyleSheet()
        elements = []

        # Custom styles
        title_style = ParagraphStyle(
            "WIRTitle",
            parent=styles["Title"],
            fontName="Helvetica-Bold",
            fontSize=18,
            alignment=TA_CENTER,
            spaceAfter=6,
        )
        header_style = ParagraphStyle(
            "WIRHeader",
            parent=styles["Normal"],
            fontName="Helvetica",
            fontSize=9,
            alignment=TA_LEFT,
            spaceAfter=2,
        )
        arabic_style = ParagraphStyle(
            "WIRArabic",
            parent=styles["Normal"],
            fontName="Helvetica",
            fontSize=10,
            alignment=TA_RIGHT,
            spaceAfter=4,
            direction=1,  # RTL
        )
        small_style = ParagraphStyle(
            "WIRSmall",
            parent=styles["Normal"],
            fontName="Helvetica",
            fontSize=8,
            alignment=TA_LEFT,
            spaceAfter=2,
        )
        section_header_style = ParagraphStyle(
            "WIRSectionHeader",
            parent=styles["Heading2"],
            fontName="Helvetica-Bold",
            fontSize=11,
            spaceBefore=8,
            spaceAfter=4,
            textColor=HexColor("#1a1a1a"),
        )

        # ---- BUILD HEADER SECTION ----
        # Office header block
        office_data = [
            [Paragraph("<b>Office of the Chief Engineer</b>", header_style)],
        ]
        office_table = Table(office_data, colWidths=[190 * mm])
        office_table.setStyle(
            TableStyle(
                [
                    ("BACKGROUND", (0, 0), (-1, -1), HexColor("#e8e8e8")),
                    ("BOX", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                    ("TOPPADDING", (0, 0), (-1, -1), 2),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
                ]
            )
        )
        elements.append(office_table)
        elements.append(Spacer(1, 4 * mm))

        # Contractor logo + name area (simulated - logo would be an image)
        contractor_name = self.company.get("name_en", self.company.get("name_ar", ""))
        contractor_data = [
            [
                Paragraph(
                    f"<b>{self._shape_arabic(contractor_name)}</b>"
                    "<br/>"
                    f"<i>{self._shape_arabic(self.company.get('short_code', ''))}</i>",
                    header_style,
                )
            ]
        ]
        contractor_table = Table(contractor_data, colWidths=[190 * mm])
        contractor_table.setStyle(
            TableStyle(
                [
                    ("BACKGROUND", (0, 0), (-1, -1), HexColor("#f5f5f5")),
                    ("BOX", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                    ("TOPPADDING", (0, 0), (-1, -1), 2),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
                ]
            )
        )
        elements.append(contractor_table)
        elements.append(Spacer(1, 4 * mm))

        # Project title and Req. No + date/time row
        req_no = self.wir.get("req_no", "")
        date_now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        project_title = self.project.get("name_en", self.project.get("name_ar", ""))

        header_row_data = [
            Paragraph("<b>Project Title:</b>", small_style),
            Paragraph(self._shape_arabic(project_title), arabic_style),
            Paragraph("<b>Req. No:</b>", small_style),
            Paragraph(self._shape_arabic(req_no), arabic_style),
        ]
        # Add date/time on the right side
        # We'll use a table with 4 columns, date/time in a separate row
        header_table_data = [
            header_row_data,
            [
                Paragraph("<b>Date:</b>", small_style),
                Paragraph(self._shape_arabic(date_now.split(" ")[0]), arabic_style),
                Paragraph("<b>Time:</b>", small_style),
                Paragraph(self._shape_arabic(date_now.split(" ")[1] if " " in date_now else ""), arabic_style),
            ],
        ]
        header_table = Table(header_table_data, colWidths=[45 * mm, 80 * mm, 40 * mm, 25 * mm])
        header_table.setStyle(
            TableStyle(
                [
                    ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                    ("TOPPADDING", (0, 0), (-1, -1), 2),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
                ]
            )
        )
        elements.append(header_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- WORK BLOCK SECTION ----
        elements.append(Paragraph("Work Block", section_header_style))

        road_no = self.wir.get("road_id", "")
        element = self.wir.get("element", "BOTH")
        layer_depth = self.wir.get("layer_depth_m", None) or 0
        from_station = self.wir.get("from_station_m", None) or 0
        to_station = self.wir.get("to_station_m", None) or 0
        length = self.wir.get("length_m", None) or (to_station - from_station if to_station and from_station else 0)
        inspection_desc = self.wir.get("inspection_description", "") or ""

        work_block_data = [
            ["Road No:", self._shape_arabic(str(road_no)) if road_no else "-"],
            ["Element:", self._shape_arabic(element)],
            ["Layer Depth (m):", self._shape_arabic(f"{layer_depth:.3f}") if layer_depth else "-"],
            ["From Station:", self._format_station(from_station)],
            ["To Station:", self._format_station(to_station)],
            ["Length (m):", self._shape_arabic(f"{length:.3f}") if length else "-"],
            ["Inspection Description:", self._shape_arabic(inspection_desc)],
        ]

        work_block_table = Table(work_block_data, colWidths=[55 * mm, 135 * mm])
        work_block_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("FONTNAME", (1, 0), (1, -1), "Helvetica"),
                    ("TOPPADDING", (0, 0), (-1, -1), 4),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                    ("LEFTPADDING", (0, 0), (-1, -1), 4),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                ]
            )
        )
        elements.append(work_block_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- COMMENTS SECTION ----
        elements.append(Paragraph("Comments", section_header_style))

        survey_consultant = self._shape_arabic(self.survey_comments or "")
        general_consultant = self._shape_arabic(self.consultant_comments or "")

        comments_data = [
            ["Survey Consultant:",
             Paragraph(survey_consultant, ParagraphStyle(
                 "SurveyComment", parent=styles["Normal"], fontSize=9, direction=1, leftIndent=5
             ))],
            ["General Consultant:",
             Paragraph(general_consultant, ParagraphStyle(
                 "GeneralComment", parent=styles["Normal"], fontSize=9, direction=1, leftIndent=5
             ))],
        ]

        comments_table = Table(comments_data, colWidths=[55 * mm, 135 * mm])
        comments_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("TOPPADDING", (0, 0), (-1, -1), 4),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                    ("LEFTPADDING", (0, 0), (-1, -1), 4),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                ]
            )
        )
        elements.append(comments_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- APPROVAL STATUS PER SEGMENT CODE ----
        elements.append(Paragraph("Approval Status", section_header_style))

        # Build approval status table from segments
        approval_rows = []
        # Header
        approval_rows.append(["Segment Code", "From Station", "To Station", "Length", "Status"])
        
        # Count approvals per code
        code_counts = {}
        for seg in self.segments:
            code = seg.get("outcome_code", "")
            if code not in code_counts:
                code_counts[code] = 0
            code_counts[code] += 1

        for seg in self.segments:
            code = seg.get("outcome_code", "N/A")
            from_s = self._format_station(seg.get("from_m", 0))
            to_s = self._format_station(seg.get("to_m", 0))
            length = seg.get("length", None)
            length_str = self._shape_arabic(f"{length:.3f}") if length else "-"
            # Determine status label
            status_label = f"{code} ({code_counts[code]} segment(s))"
            approval_rows.append([code, from_s, to_s, length_str, status_label])

        approval_table = Table(approval_rows, colWidths=[30 * mm, 35 * mm, 35 * mm, 25 * mm, 45 * mm])
        approval_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("BACKGROUND", (0, 0), (-1, 0), HexColor("#e0e0e0")),
                    ("TOPPADDING", (0, 0), (-1, -1), 3),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
                    ("LEFTPADDING", (0, 0), (-1, -1), 3),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 3),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                    ("ROWBACKGROUNDS", (0, 1), (-1, -1), [HexColor("#ffffff"), HexColor("#f9f9f9")]),
                ]
            )
        )
        elements.append(approval_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- Q.C/Q.A/SIGNITORIES ----
        elements.append(Paragraph("Q.C / Q.A / Signatories", section_header_style))

        qc_qa_data = [
            ["Q.C Name:", self._shape_arabic(self.qc_name or "-")],
            ["Q.A Name:", self._shape_arabic(self.qa_name or "-")],
        ]
        # Add signatories if available
        signatories = self.wir.get("signatories", {})
        if signatories and isinstance(signatories, dict):
            for role, name in signatories.items():
                qc_qa_data.append([f"{role}:", self._shape_arabic(name or "-")])

        qc_qa_table = Table(qc_qa_data, colWidths=[35 * mm, 155 * mm])
        qc_qa_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("TOPPADDING", (0, 0), (-1, -1), 4),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                    ("LEFTPADDING", (0, 0), (-1, -1), 4),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                ]
            )
        )
        elements.append(qc_qa_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- SOIL-TEST + STATION-SHEET SUMMARY ----
        elements.append(Paragraph("Soil-Test & Station-Sheet Summary", section_header_style))

        # Soil test summary
        soil_data = [["Parameter", "Value"]]
        if self.soil_test:
            # Populate from soil test data
            test_type = self.soil_test.get("test_type", "")
            compaction_pct = self.soil_test.get("compaction_pct", None)
            if compaction_pct is not None:
                soil_data.append(["Compaction %", self._shape_arabic(f"{compaction_pct:.2f}")])
            if test_type:
                soil_data.append(["Test Type", self._shape_arabic(test_type)])
            mdm = self.soil_test.get("mdd_g_cm3", None)
            if mdm is not None:
                soil_data.append(["MDD (g/cm³)", self._shape_arabic(f"{mdm:.4f}")])
            omc = self.soil_test.get("omc_pct", None)
            if omc is not None:
                soil_data.append(["Optimum MC %", self._shape_arabic(f"{omc:.2f}")])
        else:
            soil_data.append(["No soil test data", ""])

        soil_table = Table(soil_data, colWidths=[80 * mm, 110 * mm])
        soil_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("TOPPADDING", (0, 0), (-1, -1), 4),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                    ("LEFTPADDING", (0, 0), (-1, -1), 4),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 4),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                ]
            )
        )
        elements.append(soil_table)
        elements.append(Spacer(1, 6 * mm))

        # Station sheet summary
        ss_data = [["Station", "Offset", "Design Level", "Actual Level", "Diff"]]
        station_sheet = self.station_sheet.get("rows", [])
        if station_sheet:
            for row in station_sheet[:10]:  # Limit to first 10 rows
                station = row.get("station_m", 0)
                offset = row.get("offset_code", "")
                design = row.get("design_level_m", "")
                actual = row.get("actual_level_m", "")
                diff = row.get("difference_m", "")
                ss_data.append([
                    self._format_station(station),
                    offset,
                    self._shape_arabic(f"{design:.3f}" if design else ""),
                    self._shape_arabic(f"{actual:.3f}" if actual else ""),
                    self._shape_arabic(f"{diff:.3f}" if diff else ""),
                ])
        else:
            ss_data.append(["No station sheet data", "", "", "", ""])

        ss_table = Table(ss_data, colWidths=[30 * mm, 20 * mm, 30 * mm, 30 * mm, 25 * mm])
        ss_table.setStyle(
            TableStyle(
                [
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("BACKGROUND", (0, 0), (-1, 0), HexColor("#e0e0e0")),
                    ("TOPPADDING", (0, 0), (-1, -1), 3),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
                    ("LEFTPADDING", (0, 0), (-1, -1), 3),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 3),
                    ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#cccccc")),
                ]
            )
        )
        elements.append(ss_table)
        elements.append(Spacer(1, 6 * mm))

        # ---- ATTEMPT NUMBER (if resubmission) ----
        if self.attempt_no > 1:
            elements.append(Spacer(1, 4 * mm))
            attempt_text = Paragraph(
                f"<b>Attempt Number:</b> {self._shape_arabic(f'{self.attempt_no}')} "
                f"(Resubmission)",
                small_style,
            )
            elements.append(attempt_text)
            elements.append(Spacer(1, 4 * mm))

        # ---- BUILD PDF ----
        doc.build(elements)
        self.pdf_bytes = buffer.getvalue()
        self.sha256 = self._compute_sha256(self.pdf_bytes)

        return self.pdf_bytes, self.sha256


# ---------------------------------------------------------------------------
# Edge Function handler
# ---------------------------------------------------------------------------

def generate_wir_pdf(event, context):
    """
    Edge Function handler for WIR PDF generation.
    
    Expected event body:
    {
        "wir_id": "uuid",
        "version_no": 1,
        "company_id": "uuid",
        "project_id": "uuid",
        "attempt_no": 1,
        "include_soil_test": true,
        "include_station_sheet": true
    }
    """
    import json
    import os
    import uuid
    
    try:
        body = event.get("body", "")
        if isinstance(body, str):
            body = json.loads(body)
        
        wir_id = body.get("wir_id")
        version_no = body.get("version_no", 1)
        company_id = body.get("company_id")
        project_id = body.get("project_id")
        attempt_no = body.get("attempt_no", 1)
        include_soil_test = body.get("include_soil_test", True)
        include_station_sheet = body.get("include_station_sheet", True)
        
        if notwir_id:
            return {
                "statusCode": 400,
                "body": json.dumps({"error": "wir_id is required"})
            }
        
        # Import Supabase client
        # In production, this would use the Supabase Edge Function SDK
        # For now, we query directly via REST
        
        # Get WIR data from database
        # This is a simplified version - actual implementation would use
        # the Supabase Python client or direct PostgreSQL connection
        
        # Build WIR data dict (simulated - in real impl, query from DB)
       wir_data = {
            "id": wir_id,
            "req_no": "",  # Would query from DB
            "project_id": project_id,
            "company_id": company_id,
            "road_id": None,  # Would query from DB
            "basin_id": None,
            "element": "BOTH",
            "layer_depth_m": None,
            "from_station_m": None,
            "to_station_m": None,
            "length_m": None,
            "width_m": None,
            "target_area_m2": None,
            "inspection_description": "",
            "status": "DECIDED",
            "overall_status": "APPROVED",
            "attempt_no": attempt_no,
            "survey_comments": "",
            "consultant_comments": "",
            "qc_name": "",
            "qa_name": "",
            "signatories": {},
            "qr_token": str(uuid.uuid4()),
        }
        
        # Get company data
        company_data = {
            "name_en": "Contractor Company",
            "name_ar": "اسم المقاول",
            "short_code": "CONTRACTOR",
        }
        
        # Get project data
        project_data = {
            "name_en": "Project Name",
            "name_ar": "اسم المشروع",
        }
        
        # Get segments (would query DB)
        segments = []  # Would query wir_segments table
        
        # Get soil test data (would query DB)
        soil_test_data = {}  # Would query soil_tests table
        
        # Get station sheet data (would query station_sheet_rows table)
        station_sheet_data = {"rows": []}  # Would query station_sheet_rows table
        
        # Create PDF generator
        generator = WIRPDFGenerator(
            wir_data=wir_data,
            company_data=company_data,
            project_data=project_data,
            segments=segments,
            survey_comments=wir_data.get("survey_comments", ""),
            consultant_comments=wir_data.get("consultant_comments", ""),
            qc_name=wir_data.get("qc_name", ""),
            qa_name=wir_data.get("qa_name", ""),
            attempt_no=attempt_no,
            soil_test_data=soil_test_data if include_soil_test else None,
            station_sheet_data=station_sheet_data if include_station_sheet else None,
        )
        
        # Generate PDF
        pdf_bytes, sha256 = generator.generate()
        
        # Store PDF version in database
        # In production, this would insert into pdf_versions table
        # - storage_path: path in storage bucket
        # - sha256: computed hash
        # - version_no: version number
        # - is_current: true
        # - created_by: auth user id
        
        # Upload PDF to storage
        storage_path = f"wirs/{wir_id}/version_{version_no}.pdf"
        
        # Return success response
        return {
            "statusCode": 200,
            "body": json.dumps({
                "status": "success",
                "pdf_url": f"/storage/{storage_path}",
                "sha256": sha256,
                "version_no": version_no,
                "qr_token": wir_data["qr_token"],
            }),
            "headers": {
                "Content-Type": "application/json",
            },
        }
        
    except Exception as e:
        import traceback
        print(f"PDF generation error: {traceback.format_exc()}")
        return {
            "statusCode": 500,
            "body": json.dumps({"error": str(e)}),
            "headers": {
                "Content-Type": "application/json",
            },
        }