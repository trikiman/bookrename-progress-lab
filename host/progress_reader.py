"""Local probe consumer; no USB connection or BookPlayer access."""
import json
import math
import uuid

BUNDLE_ID = 'org.bookrename.progresslab'
MAX_BYTES = 65536


def _unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('duplicate JSON key')
        result[key] = value
    return result


def _number(value):
    if type(value) not in (float, int):
        return False
    try:
        return math.isfinite(value)
    except OverflowError:
        return False


def _uuid(value):
    if not isinstance(value, str) or len(value) != 36:
        return False
    try:
        return str(uuid.UUID(value)) == value.lower()
    except ValueError:
        return False


def validate_response(payload, request_id, requested_at, now, expected_instance=None):
    if not isinstance(payload, bytes) or len(payload) > MAX_BYTES:
        raise ValueError('invalid payload size/type')
    document = json.loads(payload, object_pairs_hook=_unique)
    if not isinstance(document, dict) or document.get('schema') != 'bookrename.progress/v1':
        raise ValueError('schema mismatch')
    if document.get('appBundleID') != BUNDLE_ID:
        raise ValueError('app mismatch')
    if not _uuid(request_id) or document.get('requestID') != request_id:
        raise ValueError('request mismatch')
    if not _uuid(document.get('instanceID')):
        raise ValueError('invalid instance')
    if expected_instance is not None and document.get('instanceID') != expected_instance:
        raise ValueError('instance mismatch')
    captured = document.get('capturedAt')
    if not all(_number(x) for x in (captured, requested_at, now)):
        raise ValueError('invalid timestamp')
    if not requested_at <= now or now - requested_at > 10:
        raise ValueError('request expired')
    if not requested_at - 2 <= captured <= now + 2 or now - captured > 10:
        raise ValueError('stale or future response')
    book = document.get('book')
    if not isinstance(book, dict) or not _uuid(book.get('bookID')):
        raise ValueError('invalid book identity')
    path = book.get('relativePath')
    if (not isinstance(path, str) or not path or len(path) > 1024 or
            '\\' in path or ':' in path or any(ord(c) < 32 for c in path) or
            any(p in ('', '.', '..') for p in path.split('/'))):
        raise ValueError('invalid relative path')
    pos, duration = book.get('positionSeconds'), book.get('durationSeconds')
    if not _number(pos) or not _number(duration) or not 0 <= pos <= duration or duration <= 0:
        raise ValueError('invalid playback position')
    if type(book.get('finished')) is not bool:
        raise ValueError('invalid finished flag')
    return document