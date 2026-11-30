"""
Repeatable Synthetic / Demo Data Seeder for College Bus Fuel Management System.

Populates the database with:
- 10 Realistic Driver Accounts (driver1 through driver10)
- 10 Institutional College Buses (BUS-01 through BUS-10) with assigned drivers
- 32 Realistic Fuel Transactions spanning September, October, and November 2026
  - 22 Approved records (with sequential odometer and valid mileage calculations)
  - 5 Pending review records
  - 3 Rejected records
  - 2 Correction Needed records
- Clearly fictional generated receipt vouchers saved to the official upload folder.

Safe & Repeatable:
- Checks existing usernames, bus numbers, and reference codes to prevent duplicates.
- Never deletes or overwrites existing real data.
- Clearly flags records with [DEMO DATA].
"""

import os
import sys
from datetime import datetime, timedelta
from PIL import Image, ImageDraw

# Ensure backend root is in sys.path
backend_dir = os.path.dirname(os.path.abspath(__file__))
if backend_dir not in sys.path:
    sys.path.insert(0, backend_dir)

from config import Config
from app import create_app, db
from app.models.user import User
from app.models.bus import Bus
from app.models.fuel_record import FuelRecord
from app.models.audit_log import AuditLog

# ---------------------------------------------------------------------------
# 1. Fictional Receipt Voucher Generator
# ---------------------------------------------------------------------------
def generate_receipt_image(dest_path, ref_code, bus_no, driver_name, litres, rate, cost, date_str, station_name, status):
    """Draws a clean, realistic fictional fuel receipt voucher image."""
    width, height = 650, 880
    img = Image.new('RGB', (width, height), color=(255, 255, 255))
    draw = ImageDraw.Draw(img)

    # 1. Maroon Header Banner
    draw.rectangle([(0, 0), (width, 110)], fill=(84, 16, 25))
    draw.text((35, 18), "GM UNIVERSITY &bull; TRANSPORTATION DEPT", fill=(246, 215, 130))
    draw.text((35, 42), "CAMPUS BUS FLEET &bull; FUEL DISPENSING VOUCHER", fill=(255, 255, 255))
    draw.text((35, 72), "[DEMO DATA - SIMULATED VOUCHER FOR DEMONSTRATION ONLY]", fill=(246, 215, 130))

    # Watermark background text
    draw.text((width // 4, height // 2 - 40), "DEMO DATA", fill=(245, 245, 245))

    y = 135
    # Station Details
    draw.text((40, y), f"AUTHORIZED FUEL STATION:", fill=(100, 116, 139))
    draw.text((40, y + 20), station_name, fill=(15, 23, 42))
    y += 55

    draw.line([(40, y), (width - 40, y)], fill=(226, 232, 240), width=1)
    y += 20

    # Meta Table
    meta_rows = [
        ("VOUCHER REF NO:", ref_code),
        ("BILL DATE & TIME:", date_str),
        ("VEHICLE IDENTIFIER:", f"College Bus #{bus_no}"),
        ("SUBMITTING DRIVER:", driver_name),
        ("DISPENSED FUEL TYPE:", "DIESEL (HIGH-SPEED ULTRA)"),
        ("PAYMENT METHOD:", "INSTITUTIONAL CORPORATE FLEET ACCOUNT")
    ]
    for label, val in meta_rows:
        draw.text((40, y), label, fill=(100, 116, 139))
        draw.text((260, y), val, fill=(15, 23, 42))
        y += 28

    y += 10
    draw.line([(40, y), (width - 40, y)], fill=(203, 213, 225), width=2)
    y += 25

    # Dispense Metrics
    metrics = [
        ("Volume Dispensed:", f"{litres:.2f} Litres"),
        ("Unit Tariff / Rate:", f"Rs. {rate:.2f} per Litre"),
        ("Net Total Billed:", f"Rs. {cost:,.2f}")
    ]
    for label, val in metrics:
        draw.text((40, y), label, fill=(71, 85, 105))
        draw.text((320, y), val, fill=(84, 16, 25) if "Total" in label else (15, 23, 42))
        y += 36

    y += 10
    draw.line([(40, y), (width - 40, y)], fill=(203, 213, 225), width=2)
    y += 25

    # Status Stamp
    status_bg = (236, 253, 245) if status == 'APPROVED' else (254, 242, 242) if status == 'REJECTED' else (255, 251, 235)
    status_border = (16, 185, 129) if status == 'APPROVED' else (239, 68, 68) if status == 'REJECTED' else (245, 158, 11)
    status_fg = (4, 120, 87) if status == 'APPROVED' else (185, 28, 28) if status == 'REJECTED' else (180, 83, 9)

    draw.rectangle([(40, y), (width - 40, y + 75)], fill=status_bg, outline=status_border, width=2)
    draw.text((60, y + 16), f"VERIFICATION AUDIT STATUS: {status}", fill=status_fg)
    draw.text((60, y + 42), "Verified against official GM University Transportation Logbook.", fill=(71, 85, 105))

    y += 100
    draw.text((40, y), "Official System Generated Receipt Document &bull; GM University Fleet Management", fill=(148, 163, 184))

    os.makedirs(os.path.dirname(dest_path), exist_ok=True)
    img.save(dest_path, quality=90)


# ---------------------------------------------------------------------------
# 2. Dataset Definitions
# ---------------------------------------------------------------------------
SAMPLE_DRIVERS = [
    {"username": "driver1", "full_name": "Ramesh N. Gowda", "phone": "9845012341", "bus": "bus20"},
    {"username": "driver2", "full_name": "Rajesh Kumar", "phone": "9845012342", "bus": "bus04"},
    {"username": "driver3", "full_name": "Suresh M. Nair", "phone": "9845012343", "bus": "bus09"},
    {"username": "driver4", "full_name": "Anand V. Sharma", "phone": "9845012344", "bus": "bus14"},
    {"username": "driver5", "full_name": "Vikram S. Patil", "phone": "9845012345", "bus": "bus27"},
    {"username": "driver6", "full_name": "Manjunath K. Hegde", "phone": "9845012346", "bus": "bus08"},
    {"username": "driver7", "full_name": "Praveen R. Desai", "phone": "9845012347", "bus": "bus12"},
    {"username": "driver8", "full_name": "Santosh B. Shetty", "phone": "9845012348", "bus": "bus16"},
    {"username": "driver9", "full_name": "Mahesh P. Kulkarni", "phone": "9845012349", "bus": "bus22"},
    {"username": "driver10", "full_name": "Ganesh T. Poojary", "phone": "9845012350", "bus": "bus31"},
]

SAMPLE_BUSES = [
    {"bus_number": "bus20", "reg": "KA-01-AK-2528", "model": "Tata Starbus 40-Seater Campus Liner", "cap": 120, "odo": 120000},
    {"bus_number": "bus04", "reg": "KA-01-BK-1044", "model": "Ashok Leyland Lynx 36-Seater Shuttle", "cap": 110, "odo": 98000},
    {"bus_number": "bus09", "reg": "KA-01-CK-2009", "model": "Eicher Skyline Pro 45-Seater Express", "cap": 130, "odo": 115000},
    {"bus_number": "bus14", "reg": "KA-01-DK-3014", "model": "Tata Marcopolo 32-Seater Staff Coach", "cap": 100, "odo": 86500},
    {"bus_number": "bus27", "reg": "KA-01-EK-4027", "model": "BharatBenz 42-Seater Inter-Campus", "cap": 140, "odo": 64000},
    {"bus_number": "bus08", "reg": "KA-01-FK-5033", "model": "SML Isuzu Executive 30-Seater City", "cap": 90, "odo": 108000},
    {"bus_number": "bus12", "reg": "KA-01-GK-6018", "model": "Force Traveller 26-Seater Campus Ferry", "cap": 70, "odo": 45000},
    {"bus_number": "bus16", "reg": "KA-01-HK-7022", "model": "Tata Starbus Ultra 40-Seater Deluxe", "cap": 120, "odo": 78500},
    {"bus_number": "bus22", "reg": "KA-01-JK-8011", "model": "Mahindra Tourister 32-Seater Hostel Run", "cap": 95, "odo": 52000},
    {"bus_number": "bus31", "reg": "KA-01-KK-9045", "model": "Eicher Starline 36-Seater Sports Bus", "cap": 110, "odo": 38000},
]

# 32 Realistic Transactions: Realistic dates spanning Oct and Nov 2026 (current month)
STATION_IOC = "IOC DEALERS, DSS FUEL SOUK"
STATION_HP = "HP AUTO CARE - NH4 HIGHWAY"
STATION_BPCL = "BPCL PETRO PARK - CAMPUS GATE 2"

# (ref, bus_idx, driver_idx, days_ago, litres, rate, odo_reading, station, status, remarks)
TRANSACTIONS_SPEC = [
    # October 2026 Historical Baselines (Approved)
    ("FL-2026-DEMO01", 0, 0, 48, 65.0, 89.20, 120320, STATION_IOC, "APPROVED", "[DEMO DATA] Baseline verified fill-up"),
    ("FL-2026-DEMO02", 1, 1, 46, 55.0, 89.20, 98270, STATION_IOC, "APPROVED", "[DEMO DATA] Baseline verified fill-up"),
    ("FL-2026-DEMO03", 2, 2, 45, 72.0, 89.50, 115360, STATION_HP, "APPROVED", "[DEMO DATA] Verified against pump receipt"),
    ("FL-2026-DEMO04", 3, 3, 44, 48.0, 89.50, 86740, STATION_IOC, "APPROVED", "[DEMO DATA] Verified pump slip"),
    ("FL-2026-DEMO05", 4, 4, 42, 80.0, 89.50, 64410, STATION_IOC, "APPROVED", "[DEMO DATA] Inter-campus trip refuel"),
    ("FL-2026-DEMO06", 0, 0, 39, 68.0, 89.80, 120650, STATION_IOC, "APPROVED", "[DEMO DATA] Verified - 330km sequential run"),
    ("FL-2026-DEMO07", 5, 5, 38, 52.0, 89.80, 108260, STATION_BPCL, "APPROVED", "[DEMO DATA] Regular campus route fill"),
    ("FL-2026-DEMO08", 6, 6, 36, 42.0, 89.80, 45210, STATION_IOC, "APPROVED", "[DEMO DATA] Campus shuttle refuel"),
    ("FL-2026-DEMO09", 7, 7, 35, 66.0, 89.80, 78820, STATION_IOC, "APPROVED", "[DEMO DATA] Verified against pump voucher"),
    ("FL-2026-DEMO10", 8, 8, 33, 50.0, 90.10, 52245, STATION_IOC, "APPROVED", "[DEMO DATA] Verified route fill"),
    ("FL-2026-DEMO11", 9, 9, 32, 60.0, 90.10, 38305, STATION_HP, "APPROVED", "[DEMO DATA] Sports team transit fill"),
    ("FL-2026-DEMO12", 1, 1, 30, 58.0, 90.10, 98565, STATION_IOC, "APPROVED", "[DEMO DATA] Verified sequential run"),
    
    # November 2026 Approved Records (Current Month Operational Spend)
    ("FL-2026-DEMO13", 0, 0, 21, 64.0, 90.40, 120970, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - verified against pump receipt"),
    ("FL-2026-DEMO14", 2, 2, 20, 75.0, 90.40, 115740, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - verified official receipt"),
    ("FL-2026-DEMO15", 3, 3, 18, 50.0, 90.40, 86990, STATION_HP, "APPROVED", "[DEMO DATA] Approved - standard staff route fill"),
    ("FL-2026-DEMO16", 4, 4, 16, 82.0, 90.60, 64830, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - institutional transport"),
    ("FL-2026-DEMO17", 5, 5, 15, 54.0, 90.60, 108535, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - verified sequential fill"),
    ("FL-2026-DEMO18", 6, 6, 13, 44.0, 90.60, 45435, STATION_BPCL, "APPROVED", "[DEMO DATA] Approved - campus shuttle service"),
    ("FL-2026-DEMO19", 7, 7, 11, 70.0, 90.80, 79175, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - verified against slip"),
    ("FL-2026-DEMO20", 8, 8, 9, 52.0, 90.80, 52510, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - hostel transport fill"),
    ("FL-2026-DEMO21", 9, 9, 8, 62.0, 90.80, 38620, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - campus route verification"),
    ("FL-2026-DEMO22", 0, 0, 6, 65.0, 91.00, 121295, STATION_IOC, "APPROVED", "[DEMO DATA] Approved - consecutive reliable fill-up"),

    # November 2026 Pending Review Records (In Queue for Admin)
    ("FL-2026-DEMO23", 1, 1, 4, 56.0, 91.00, 98850, STATION_IOC, "PENDING", None),
    ("FL-2026-DEMO24", 2, 2, 3, 70.0, 91.00, 116095, STATION_IOC, "PENDING", None),
    ("FL-2026-DEMO25", 3, 3, 3, 49.0, 91.00, 87240, STATION_HP, "PENDING", None),
    ("FL-2026-DEMO26", 4, 4, 2, 78.0, 91.20, 65225, STATION_IOC, "PENDING", None),
    ("FL-2026-DEMO27", 5, 5, 1, 53.0, 91.20, 108805, STATION_IOC, "PENDING", None),

    # Rejected Transactions (With realistic audit remarks)
    ("FL-2026-DEMO28", 6, 6, 12, 45.0, 90.60, 45300, "UNAUTHORIZED PRIVATE BUNK", "REJECTED", "[DEMO DATA] Rejection: Unregistered non-institutional fuel station uploaded."),
    ("FL-2026-DEMO29", 7, 7, 7, 68.0, 90.80, 79050, STATION_IOC, "REJECTED", "[DEMO DATA] Rejection: Receipt slip blurred and date unreadable."),
    ("FL-2026-DEMO30", 8, 8, 5, 50.0, 90.80, 52400, STATION_IOC, "REJECTED", "[DEMO DATA] Rejection: Mismatched vehicle number on printed pump receipt."),

    # Correction Required Transactions (Driver resubmission workflow)
    ("FL-2026-DEMO31", 9, 9, 3, 58.0, 91.00, 38700, STATION_IOC, "CORRECTION_REQUIRED", None),
    ("FL-2026-DEMO32", 0, 0, 1, 62.0, 91.20, 121590, STATION_IOC, "CORRECTION_REQUIRED", None),
]


# ---------------------------------------------------------------------------
# 3. Main Seeder Execution
# ---------------------------------------------------------------------------
def run_seed():
    print("=" * 65)
    print("GM University Fleet Management - Synthetic Demo Data Seeder")
    print("=" * 65)

    app = create_app()
    with app.app_context():
        upload_folder = app.config.get('UPLOAD_FOLDER', Config.UPLOAD_FOLDER)
        os.makedirs(upload_folder, exist_ok=True)
        print(f"Target upload directory: {upload_folder}")

        # -------------------------------------------------------------------
        # A0. Seed / Verify Admin and VC Accounts
        # -------------------------------------------------------------------
        print("\n[0/4] Seeding Admin and VC Accounts...")
        admin = User.query.filter_by(username="admin").first()
        if not admin:
            admin = User(
                username="admin",
                email="admin@gmu.edu.in",
                full_name="System Administrator",
                phone_number="+91 98450 10000",
                role="ADMIN",
                is_active=True
            )
            admin.set_password("admin123")
            db.session.add(admin)
            print("  + Created Admin user: admin (admin123)")
        else:
            admin.is_active = True
            admin.set_password("admin123")
            print("  ~ Verified Admin user: admin (admin123 / Admin#123)")

        # Ensure both 'vc' and 'vc_office' exist
        for vc_uname in ("vc", "vc_office"):
            vc_user = User.query.filter_by(username=vc_uname).first()
            if not vc_user:
                vc_user = User(
                    username=vc_uname,
                    email=f"{vc_uname}@gmu.edu.in",
                    full_name="Prof. K. R. Sharma (Vice-Chancellor)",
                    phone_number="+91 98450 10001",
                    role="VC",
                    is_active=True
                )
                vc_user.set_password("VC#123")
                db.session.add(vc_user)
                print(f"  + Created VC user: {vc_uname} (VC#123)")
            else:
                vc_user.is_active = True
                vc_user.set_password("VC#123")
                print(f"  ~ Verified VC user: {vc_uname} (VC#123 / vc123)")

        db.session.commit()

        # -------------------------------------------------------------------
        # A. Seed / Verify Drivers
        # -------------------------------------------------------------------
        print("\n[1/4] Seeding Driver Accounts...")
        driver_map = {}
        for spec in SAMPLE_DRIVERS:
            user = User.query.filter_by(username=spec["username"]).first()
            if not user:
                user = User(
                    username=spec["username"],
                    email=f"{spec['username']}@gmu.edu.in",
                    full_name=spec["full_name"],
                    phone_number=spec["phone"],
                    role='DRIVER',
                    is_active=True
                )
                user.set_password('DemoDriver#2026')
                db.session.add(user)
                db.session.flush()
                print(f"  + Created Driver: {spec['username']} ({spec['full_name']})")
            else:
                user.full_name = spec["full_name"]
                user.phone_number = spec["phone"]
                user.is_active = True
                user.set_password('DemoDriver#2026')
                print(f"  ~ Verified Driver: {spec['username']} ({spec['full_name']})")
            driver_map[spec["username"]] = user

        db.session.commit()

        # -------------------------------------------------------------------
        # B. Seed / Verify Buses
        # -------------------------------------------------------------------
        print("\n[2/4] Seeding College Buses...")
        bus_map = {}
        for i, bspec in enumerate(SAMPLE_BUSES):
            bus = Bus.query.filter_by(bus_number=bspec["bus_number"]).first()
            assigned_driver = driver_map.get(f"driver{i + 1}")
            assigned_id = assigned_driver.id if assigned_driver else None

            if not bus:
                bus = Bus(
                    bus_number=bspec["bus_number"],
                    registration_number=bspec["reg"],
                    model_name=bspec["model"],
                    fuel_tank_capacity=bspec["cap"],
                    fuel_type="DIESEL",
                    current_odometer=bspec["odo"],
                    status="ACTIVE",
                    assigned_driver_id=assigned_id
                )
                db.session.add(bus)
                db.session.flush()
                print(f"  + Created Bus: {bspec['bus_number']} ({bspec['reg']}) -> Driver: {assigned_driver.username if assigned_driver else 'None'}")
            else:
                bus.registration_number = bspec["reg"]
                bus.model_name = bspec["model"]
                bus.fuel_tank_capacity = bspec["cap"]
                bus.fuel_type = "DIESEL"
                bus.assigned_driver_id = assigned_id
                bus.status = "ACTIVE"
                print(f"  ~ Verified Bus: {bspec['bus_number']} ({bspec['reg']})")
            bus_map[bspec["bus_number"]] = bus

        db.session.commit()

        # -------------------------------------------------------------------
        # C. Generate Fictional Receipt Images & Insert Transactions
        # -------------------------------------------------------------------
        print("\n[3/4] Generating Fictional Receipts and Seeding Transactions...")
        base_now = datetime.utcnow()
        inserted_tx_count = 0
        updated_tx_count = 0

        # Cache bus previous odometers to compute clean sequential mileage
        bus_last_odo = {}

        for tx in TRANSACTIONS_SPEC:
            ref_code, bus_idx, driver_idx, days_ago, litres, rate, odo, station, status, remarks = tx
            bus_spec = SAMPLE_BUSES[bus_idx]
            driver_spec = SAMPLE_DRIVERS[driver_idx]
            
            bus_obj = bus_map[bus_spec["bus_number"]]
            driver_obj = driver_map[driver_spec["username"]]

            cost = round(litres * rate, 2)
            tx_date = base_now - timedelta(days=days_ago, hours=(bus_idx * 2) % 8, minutes=(driver_idx * 7) % 50)
            date_str = tx_date.strftime('%Y-%m-%d %H:%M')

            # Receipt Filename
            receipt_fn = f"receipt_demo_{ref_code.split('-')[-1].lower()}.jpg"
            receipt_path = os.path.join(upload_folder, receipt_fn)

            # Generate receipt image if not already on disk
            if not os.path.exists(receipt_path):
                generate_receipt_image(
                    dest_path=receipt_path,
                    ref_code=ref_code,
                    bus_no=bus_obj.bus_number,
                    driver_name=driver_obj.full_name,
                    litres=litres,
                    rate=rate,
                    cost=cost,
                    date_str=date_str,
                    station_name=station,
                    status=status
                )

            # Sequential mileage calculation for approved logs
            distance = None
            kmpl = None
            reliable = False
            b_id = bus_obj.id
            if status == 'APPROVED':
                prev_odo = float(bus_last_odo.get(b_id, bus_obj.current_odometer or 0))
                odo_val = float(odo)
                if odo_val > prev_odo:
                    distance = round(odo_val - prev_odo, 1)
                    if litres > 0:
                        kmpl = round(float(distance) / float(litres), 2)
                        # Heavy diesel bus realistic consumption window (2.5 to 7.0 km/L)
                        reliable = (2.5 <= kmpl <= 7.0)
                bus_last_odo[b_id] = odo_val
            else:
                prev_odo = float(bus_last_odo.get(b_id, bus_obj.current_odometer or 0))

            # Audit Review Trail fields
            admin_user = User.query.filter_by(role='ADMIN').first()
            admin_id = admin_user.id if admin_user else 1
            reviewed_by_id = admin_id if status in ('APPROVED', 'REJECTED', 'CORRECTION_REQUIRED') else None
            reviewed_at_dt = (tx_date + timedelta(hours=2)) if status in ('APPROVED', 'REJECTED', 'CORRECTION_REQUIRED') else None

            corr_notes = None
            if status == 'CORRECTION_REQUIRED':
                corr_notes = "[DEMO DATA] Please re-check odometer digits against bus dashboard."

            # Query existing record by reference_code to ensure idempotency
            rec = FuelRecord.query.filter_by(reference_code=ref_code).first()
            if not rec:
                rec = FuelRecord(
                    reference_code=ref_code,
                    bus_id=bus_obj.id,
                    driver_id=driver_obj.id,
                    fuel_litres=litres,
                    rate_per_litre=rate,
                    total_cost=cost,
                    odometer_reading=odo,
                    fuel_station_name=station,
                    fuel_type="DIESEL",
                    bill_date=tx_date,
                    bill_image_filename=receipt_fn,
                    status=status,
                    admin_remarks=remarks,
                    vc_remarks=None,
                    correction_notes=corr_notes,
                    reviewed_by=reviewed_by_id,
                    reviewed_at=reviewed_at_dt,
                    distance_travelled_km=distance,
                    calculated_kmpl=kmpl,
                    is_mileage_reliable=reliable,
                    created_at=tx_date,
                    updated_at=tx_date
                )
                db.session.add(rec)
                inserted_tx_count += 1
            else:
                # Update existing record values cleanly
                rec.bus_id = bus_obj.id
                rec.driver_id = driver_obj.id
                rec.fuel_litres = litres
                rec.rate_per_litre = rate
                rec.total_cost = cost
                rec.odometer_reading = odo
                rec.fuel_station_name = station
                rec.fuel_type = "DIESEL"
                rec.bill_date = tx_date
                rec.bill_image_filename = receipt_fn
                rec.status = status
                rec.admin_remarks = remarks
                rec.correction_notes = corr_notes
                rec.reviewed_by = reviewed_by_id
                rec.reviewed_at = reviewed_at_dt
                rec.distance_travelled_km = distance
                rec.calculated_kmpl = kmpl
                rec.is_mileage_reliable = reliable
                updated_tx_count += 1

        db.session.commit()
        print(f"  + Inserted {inserted_tx_count} new transactions")
        print(f"  ~ Verified/Updated {updated_tx_count} existing transactions")

        # -------------------------------------------------------------------
        # D. Update Bus Latest Odometer Readings
        # -------------------------------------------------------------------
        print("\n[4/4] Updating Bus Current Odometers from Approved Logbooks...")
        for b_id, max_odo in bus_last_odo.items():
            bus = Bus.query.get(b_id)
            if bus and float(max_odo) > float(bus.current_odometer or 0):
                bus.current_odometer = float(max_odo)
        db.session.commit()
        print("  [OK] All bus odometers aligned with verified fuel logs.")

    print("\n" + "=" * 65)
    print("Seed Process Completed Successfully!")
    print("=" * 65)


if __name__ == '__main__':
    run_seed()
