import io
import csv
import calendar
from datetime import datetime, timedelta
from flask import Blueprint, Response, request, send_file, jsonify
from flask_jwt_extended import verify_jwt_in_request, get_jwt_identity, decode_token
from reportlab.lib.pagesizes import letter, landscape
from reportlab.lib import colors
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.pdfgen import canvas
from app.models.fuel_record import FuelRecord
from app.models.user import User
from app.utils.timezone_helpers import utc_now, ist_now, format_ist_datetime, format_ist_date

report_bp = Blueprint('reports', __name__, url_prefix='/api/reports')

def get_report_actor():
    """
    Authenticates actor via either Authorization header or token query parameter.
    Verifies that the actor has ADMIN or VC role.
    """
    user = None
    # 1. Attempt standard Authorization header
    try:
        verify_jwt_in_request(optional=True)
        user_id = get_jwt_identity()
        if user_id:
            user = User.query.get(int(user_id))
    except Exception:
        pass

    # 2. Attempt token in query string (used for direct browser PDF downloads)
    if not user:
        token_param = request.args.get('token')
        if token_param:
            try:
                decoded = decode_token(token_param)
                user_id = decoded.get('sub')
                if user_id:
                    user = User.query.get(int(user_id))
            except Exception:
                pass

    if not user or not user.is_active:
        return None, "Authentication required. Please log in with an authorized account."

    if user.role not in ('ADMIN', 'VC'):
        return None, f"Access forbidden: Role '{user.role}' is not authorized to generate institutional fuel reports."

    return user, None


class NumberedCanvas(canvas.Canvas):
    """Adds page numbers and footer to each page of the ReportLab document."""
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._saved_page_states = []

    def showPage(self):
        self._saved_page_states.append(dict(self.__dict__))
        self._startPage()

    def save(self):
        num_pages = len(self._saved_page_states)
        for state in self._saved_page_states:
            self.__dict__.update(state)
            self.draw_page_number(num_pages)
            super().showPage()
        super().save()

    def draw_page_number(self, page_count):
        self.saveState()
        self.setFont("Helvetica", 8)
        self.setFillColor(colors.HexColor('#64748B'))
        
        # Left footer: Institutional note
        self.drawString(
            28, 18,
            "GM University • College Bus Fuel Management System • Confidential & Institutional Record"
        )
        
        # Right footer: Page numbers
        page_str = f"Page {self._pageNumber} of {page_count}"
        self.drawRightString(764, 18, page_str)
        
        # Thin divider rule above footer
        self.setStrokeColor(colors.HexColor('#CBD5E1'))
        self.setLineWidth(0.5)
        self.line(28, 28, 764, 28)
        self.restoreState()


@report_bp.route('/fuel-pdf', methods=['GET'])
def export_fuel_pdf():
    """
    Generates a formal, beautifully formatted PDF audit & fuel consumption report
    for Weekly, Monthly, Yearly, or Custom periods from actual database records.
    Accessible to both ADMIN and VC roles.
    """
    actor, err_msg = get_report_actor()
    if not actor:
        return jsonify({'error': err_msg}), 403

    period = request.args.get('period', 'monthly').lower()
    offset = int(request.args.get('offset', 0))
    start_date_str = request.args.get('start_date')
    end_date_str = request.args.get('end_date')

    # Determine reference date based on latest records or current time
    latest_rec = FuelRecord.query.order_by(FuelRecord.bill_date.desc()).first()
    anchor_date = latest_rec.bill_date if latest_rec else datetime.utcnow()

    # Calculate date boundaries matching analytics engine
    if start_date_str and end_date_str:
        try:
            start_dt = datetime.strptime(start_date_str, '%Y-%m-%d')
            end_dt = datetime.strptime(end_date_str, '%Y-%m-%d').replace(hour=23, minute=59, second=59)
            period_label = f"Custom Period ({start_dt.strftime('%b %d, %Y')} – {end_dt.strftime('%b %d, %Y')})"
            file_period = "Custom"
        except ValueError:
            period = 'monthly'

    if period == 'weekly':
        target_date = anchor_date + timedelta(weeks=offset)
        start_of_week = target_date - timedelta(days=target_date.weekday())
        start_dt = datetime(start_of_week.year, start_of_week.month, start_of_week.day, 0, 0, 0)
        end_dt = start_dt + timedelta(days=6, hours=23, minutes=59, seconds=59)
        period_label = f"Weekly Report ({start_dt.strftime('%b %d, %Y')} – {end_dt.strftime('%b %d, %Y')})"
        file_period = f"Weekly_{start_dt.strftime('%Y%m%d')}"

    elif period == 'yearly':
        y = anchor_date.year + offset
        start_dt = datetime(y, 1, 1, 0, 0, 0)
        end_dt = datetime(y, 12, 31, 23, 59, 59)
        period_label = f"Yearly Report (Calendar Year {y})"
        file_period = f"Yearly_{y}"

    else:
        # Default: Monthly
        y = anchor_date.year
        m = anchor_date.month + offset
        while m > 12:
            m -= 12
            y += 1
        while m < 1:
            m += 12
            y -= 1
        _, last_day = calendar.monthrange(y, m)
        start_dt = datetime(y, m, 1, 0, 0, 0)
        end_dt = datetime(y, m, last_day, 23, 59, 59)
        period_label = f"Monthly Report ({start_dt.strftime('%B %Y')})"
        file_period = f"Monthly_{start_dt.strftime('%Y_%m')}"

    # Fetch actual records within this exact period
    records = FuelRecord.query.filter(
        FuelRecord.bill_date >= start_dt,
        FuelRecord.bill_date <= end_dt
    ).order_by(FuelRecord.bill_date.desc(), FuelRecord.id.desc()).all()

    # Dynamic metrics calculated strictly from actual database records
    total_submissions = len(records)
    approved_recs = [r for r in records if r.status == 'APPROVED']
    pending_recs = [r for r in records if r.status == 'PENDING']
    rejected_recs = [r for r in records if r.status == 'REJECTED']
    correction_recs = [r for r in records if r.status == 'CORRECTION_REQUIRED']

    approved_spend = sum(float(r.total_cost) for r in approved_recs)
    approved_litres = sum(float(r.fuel_litres) for r in approved_recs)
    total_spend = sum(float(r.total_cost) for r in records)
    total_litres = sum(float(r.fuel_litres) for r in records)
    buses_count = len(set(r.bus_id for r in records if r.bus_id))
    avg_rate = (sum(float(r.rate_per_litre) for r in records) / total_submissions) if total_submissions > 0 else 0.0

    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=landscape(letter),
        rightMargin=28,
        leftMargin=28,
        topMargin=26,
        bottomMargin=36
    )

    styles = getSampleStyleSheet()

    # Custom typography styles
    title_style = ParagraphStyle(
        'DocTitle',
        parent=styles['Heading1'],
        fontSize=15,
        leading=18,
        textColor=colors.HexColor('#541019'),
        fontName='Helvetica-Bold'
    )
    subtitle_style = ParagraphStyle(
        'DocSubtitle',
        parent=styles['Normal'],
        fontSize=8.5,
        leading=11,
        textColor=colors.HexColor('#475569')
    )
    meta_label_style = ParagraphStyle(
        'MetaLabel',
        parent=styles['Normal'],
        fontSize=8,
        leading=10.5,
        alignment=2,  # Right aligned
        textColor=colors.HexColor('#334155')
    )
    kpi_title_style = ParagraphStyle(
        'KPITitle',
        parent=styles['Normal'],
        fontSize=7,
        leading=9,
        textColor=colors.HexColor('#64748B'),
        fontName='Helvetica-Bold',
        alignment=1  # Center aligned
    )
    kpi_value_style = ParagraphStyle(
        'KPIValue',
        parent=styles['Normal'],
        fontSize=12,
        leading=14,
        textColor=colors.HexColor('#541019'),
        fontName='Helvetica-Bold',
        alignment=1  # Center aligned
    )
    kpi_sub_style = ParagraphStyle(
        'KPISub',
        parent=styles['Normal'],
        fontSize=6.5,
        leading=8.5,
        textColor=colors.HexColor('#475569'),
        alignment=1
    )
    th_style = ParagraphStyle(
        'TableHeader',
        parent=styles['Normal'],
        fontSize=7.5,
        leading=9.5,
        textColor=colors.white,
        fontName='Helvetica-Bold'
    )
    td_style = ParagraphStyle(
        'TableCell',
        parent=styles['Normal'],
        fontSize=7,
        leading=9,
        textColor=colors.HexColor('#1E293B')
    )
    td_mono_style = ParagraphStyle(
        'TableCellMono',
        parent=styles['Normal'],
        fontSize=7,
        leading=9,
        textColor=colors.HexColor('#1E293B'),
        fontName='Courier-Bold'
    )

    elements = []

    # 1. Header Section
    header_table_data = [
        [
            Paragraph("<b>GM UNIVERSITY</b>", title_style),
            Paragraph(f"<b>Reporting Scope:</b> {period_label}", meta_label_style)
        ],
        [
            Paragraph("Department of Transportation & Fleet Management • Bus Fuel Audit Report", subtitle_style),
            Paragraph(f"<b>Generated On:</b> {format_ist_datetime(utc_now())} IST", meta_label_style)
        ],
        [
            Paragraph("Authorized Petrol Bunk: <b>IOC DEALERS, DSS FUEL SOUK</b>", subtitle_style),
            Paragraph(f"<b>Reviewer:</b> {actor.full_name} ({actor.role})", meta_label_style)
        ]
    ]
    header_table = Table(header_table_data, colWidths=[450, 286])
    header_table.setStyle(TableStyle([
        ('VALIGN', (0, 0), (-1, -1), 'TOP'),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 1.5),
        ('TOPPADDING', (0, 0), (-1, -1), 1.5),
        ('LEFTPADDING', (0, 0), (-1, -1), 0),
        ('RIGHTPADDING', (0, 0), (-1, -1), 0),
    ]))
    elements.append(header_table)
    elements.append(Spacer(1, 10))

    # 2. Executive KPI Summary Cards
    kpi_data = [
        [
            Paragraph("APPROVED DIESEL SPEND", kpi_title_style),
            Paragraph("DIESEL ISSUED", kpi_title_style),
            Paragraph("FLEET SUBMISSIONS", kpi_title_style),
            Paragraph("AVERAGE RATE", kpi_title_style),
            Paragraph("ACTIVE BUSES", kpi_title_style)
        ],
        [
            Paragraph(f"₹{approved_spend:,.2f}", kpi_value_style),
            Paragraph(f"{approved_litres:,.1f} L", kpi_value_style),
            Paragraph(f"{total_submissions} Bills", kpi_value_style),
            Paragraph(f"₹{avg_rate:.2f} / L", kpi_value_style),
            Paragraph(f"{buses_count} Buses", kpi_value_style)
        ],
        [
            Paragraph(f"Total Logged: ₹{total_spend:,.2f}", kpi_sub_style),
            Paragraph(f"Logged Vol: {total_litres:,.1f} L", kpi_sub_style),
            Paragraph(f"Appr: {len(approved_recs)} | Pend: {len(pending_recs)} | Rej: {len(rejected_recs)}", kpi_sub_style),
            Paragraph("Standard Institutional IOC Rate", kpi_sub_style),
            Paragraph("Institutional Fleet Buses", kpi_sub_style)
        ]
    ]
    kpi_table = Table(kpi_data, colWidths=[147, 147, 148, 147, 147])
    kpi_table.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, -1), colors.HexColor('#F8FAFC')),
        ('BOX', (0, 0), (-1, -1), 0.75, colors.HexColor('#CBD5E1')),
        ('INNERGRID', (0, 0), (-1, -1), 0.5, colors.HexColor('#E2E8F0')),
        ('TOPPADDING', (0, 0), (-1, -1), 4),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 4),
        ('ALIGN', (0, 0), (-1, -1), 'CENTER'),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
    ]))
    elements.append(kpi_table)
    elements.append(Spacer(1, 10))

    # 3. Detailed Fuel Records Table
    table_header = [
        Paragraph("<b>Ref Code</b>", th_style),
        Paragraph("<b>Date & Time (IST)</b>", th_style),
        Paragraph("<b>Bus & Reg</b>", th_style),
        Paragraph("<b>Driver Name</b>", th_style),
        Paragraph("<b>Station Name</b>", th_style),
        Paragraph("<b>Volume</b>", th_style),
        Paragraph("<b>Rate / L</b>", th_style),
        Paragraph("<b>Total Cost</b>", th_style),
        Paragraph("<b>Odometer</b>", th_style),
        Paragraph("<b>Status</b>", th_style)
    ]

    records_data = [table_header]

    if not records:
        empty_cell = Paragraph(
            "<i>No fuel transaction records recorded during this reporting window.</i>",
            td_style
        )
        records_data.append([empty_cell] + [''] * 9)
    else:
        for r in records:
            status_color = '#15803D' if r.status == 'APPROVED' else (
                '#B45309' if r.status == 'PENDING' else (
                    '#B91C1C' if r.status == 'REJECTED' else '#1D4ED8'
                )
            )
            status_cell = Paragraph(
                f"<font color='{status_color}'><b>{r.status}</b></font>",
                td_style
            )
            
            bus_str = f"<b>{r.bus.bus_number if r.bus else 'Bus'}</b><br/>{r.bus.registration_number if r.bus else ''}"
            driver_str = r.driver.full_name if r.driver else 'Unassigned'
            date_str = format_ist_datetime(r.bill_date, include_seconds=False) if r.bill_date else '—'
            odo_str = f"{float(r.odometer_reading):,.0f} km" if r.odometer_reading else '—'
            station_str = (r.fuel_station_name or 'IOC Souk')[:24]

            records_data.append([
                Paragraph(r.reference_code, td_mono_style),
                Paragraph(date_str, td_style),
                Paragraph(bus_str, td_style),
                Paragraph(driver_str, td_style),
                Paragraph(station_str, td_style),
                Paragraph(f"{float(r.fuel_litres):.1f} L", td_mono_style),
                Paragraph(f"₹{float(r.rate_per_litre):.2f}", td_mono_style),
                Paragraph(f"<b>₹{float(r.total_cost):,.2f}</b>", td_mono_style),
                Paragraph(odo_str, td_mono_style),
                status_cell
            ])

    # Table Column Widths: Sum = 736 pt (fits nicely in 792 pt letter landscape with 28pt margins on both sides)
    col_widths = [74, 76, 76, 88, 106, 56, 56, 74, 60, 70]
    rec_table = Table(records_data, colWidths=col_widths, repeatRows=1)

    t_style = [
        ('BACKGROUND', (0, 0), (-1, 0), colors.HexColor('#541019')),
        ('TEXTCOLOR', (0, 0), (-1, 0), colors.white),
        ('ALIGN', (0, 0), (-1, -1), 'LEFT'),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('TOPPADDING', (0, 0), (-1, -1), 3),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 3),
        ('LEFTPADDING', (0, 0), (-1, -1), 4),
        ('RIGHTPADDING', (0, 0), (-1, -1), 4),
        ('GRID', (0, 0), (-1, -1), 0.5, colors.HexColor('#E2E8F0')),
    ]

    # Alternating row background colors
    for i in range(1, len(records_data)):
        bg = colors.HexColor('#FFFFFF') if i % 2 == 1 else colors.HexColor('#F8FAFC')
        t_style.append(('BACKGROUND', (0, i), (-1, i), bg))

    if not records:
        t_style.append(('SPAN', (0, 1), (-1, 1)))
        t_style.append(('ALIGN', (0, 1), (-1, 1), 'CENTER'))

    rec_table.setStyle(TableStyle(t_style))
    elements.append(rec_table)

    doc.build(elements, canvasmaker=NumberedCanvas)

    buffer.seek(0)
    download_filename = f"GMU_Fuel_Report_{file_period}_{ist_now().strftime('%Y%m%d_%H%M%S')}.pdf"

    return send_file(
        buffer,
        mimetype='application/pdf',
        as_attachment=True,
        download_name=download_filename
    )
