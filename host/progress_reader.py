"""Local probe consumer; no USB connection or BookPlayer access."""
import json


def validate_response(payload, request_id, requested_at, now, expected_instance=None):
    document = json.loads(payload)
    if document.get('schema') != 'bookrename.progress/v1':
        raise ValueError('schema mismatch')
    if document.get('appBundleID') != 'org.bookrename.progresslab':
        raise ValueError('app mismatch')
    if document.get('requestID') != request_id:
        raise ValueError('request mismatch')
    if expected_instance is not None and document.get('instanceID') != expected_instance:
        raise ValueError('instance mismatch')
    if not requested_at - 2 <= document['capturedAt'] <= now + 2 or now - document['capturedAt'] > 10:
        raise ValueError('stale or future response')
    return document