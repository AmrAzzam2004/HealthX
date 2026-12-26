from werkzeug.security import check_password_hash


def password_matches(account, password):
    """Check a password; accounts created before hashing was added still hold plain text passwords."""
    stored = account["password"] if account else ""
    if stored.startswith(("pbkdf2:", "scrypt:")):
        return check_password_hash(stored, password)
    return bool(account) and stored == password
