import os
import uuid
from flask import current_app
from werkzeug.utils import secure_filename

ALLOWED_EXTENSIONS = {'png', 'jpg', 'jpeg', 'webp', 'pdf'}

def allowed_file(filename):
    """Verifies that uploaded file has an approved image/document extension."""
    return '.' in filename and filename.rsplit('.', 1)[1].lower() in ALLOWED_EXTENSIONS

def save_receipt_image(file_storage):
    """
    Saves an uploaded fuel receipt image securely using a randomized UUID prefix.
    Returns:
        filename (str): The unique filename stored in uploads directory.
    """
    if not file_storage or not file_storage.filename:
        return None

    filename = secure_filename(file_storage.filename)
    if not allowed_file(filename):
        raise ValueError(f"Unsupported file format. Permitted types: {', '.join(ALLOWED_EXTENSIONS)}")

    ext = filename.rsplit('.', 1)[1].lower()
    unique_filename = f"receipt_{uuid.uuid4().hex[:12]}.{ext}"

    upload_folder = current_app.config['UPLOAD_FOLDER']
    os.makedirs(upload_folder, exist_ok=True)
    destination_path = os.path.join(upload_folder, unique_filename)

    file_storage.seek(0)
    file_storage.save(destination_path)
    file_storage.seek(0)

    return unique_filename

def save_uploaded_bill(file_storage):
    """Compatibility wrapper returning dictionary for legacy endpoints."""
    fn = save_receipt_image(file_storage)
    upload_folder = current_app.config['UPLOAD_FOLDER']
    dest = os.path.join(upload_folder, fn) if fn else None
    return {
        'filename': fn,
        'filepath': dest,
        'image_hash': None
    }

def compute_image_hash(file_path):
    """Lightweight stub returning None (duplicate image hashing removed)."""
    return None
