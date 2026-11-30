from datetime import datetime, timezone, timedelta

# Indian Standard Time (IST) is UTC+05:30 (Asia/Kolkata)
# Permanent offset: India does not observe Daylight Saving Time (DST)
IST = timezone(timedelta(hours=5, minutes=30), name='IST')

def utc_now():
    """Returns current timezone-aware UTC datetime."""
    return datetime.now(timezone.utc)

def ist_now():
    """Returns current timezone-aware Indian Standard Time (Bengaluru) datetime."""
    return datetime.now(IST)

def to_ist(dt):
    """
    Converts a datetime object to timezone-aware IST.
    If dt is naive (as stored in MySQL DATETIME columns), it is assumed to be UTC.
    """
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(IST)

def format_iso_utc(dt):
    """
    Serializes a datetime into standard ISO-8601 with explicit 'Z' UTC indicator.
    Ensures frontend parsers consistently interpret it as UTC before converting to IST.
    """
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    utc_dt = dt.astimezone(timezone.utc)
    return utc_dt.strftime('%Y-%m-%dT%H:%M:%S.%f')[:-3] + 'Z'

def format_ist_datetime(dt, include_seconds=True):
    """
    Formats a datetime into Bengaluru IST: DD-MM-YYYY HH:MM:SS AM/PM
    """
    if dt is None:
        return None
    dt_ist = to_ist(dt)
    if include_seconds:
        return dt_ist.strftime('%d-%m-%Y %I:%M:%S %p')
    return dt_ist.strftime('%d-%m-%Y %I:%M %p')

def format_ist_date(dt):
    """
    Formats a datetime into Bengaluru IST date: DD-MM-YYYY
    """
    if dt is None:
        return None
    dt_ist = to_ist(dt)
    return dt_ist.strftime('%d-%m-%Y')

def format_ist_time(dt, include_seconds=True):
    """
    Formats a datetime into Bengaluru IST time: HH:MM:SS AM/PM
    """
    if dt is None:
        return None
    dt_ist = to_ist(dt)
    if include_seconds:
        return dt_ist.strftime('%I:%M:%S %p')
    return dt_ist.strftime('%I:%M %p')
