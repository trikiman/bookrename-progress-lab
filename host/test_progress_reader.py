import importlib.util
import json
import time
import unittest
import uuid
from pathlib import Path
from typing import Any


class ReaderTests(unittest.TestCase):
    def reader(self):
        path = Path(__file__).with_name('progress_reader.py')
        self.assertTrue(path.is_file(), 'Fresh progress reader is not implemented yet')
        spec = importlib.util.spec_from_file_location('progress_reader', path)
        assert spec is not None and spec.loader is not None
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module

    def test_reads_only_matching_fresh_nonce_and_returns_position(self):
        now = time.time()
        request_id = str(uuid.uuid4())
        instance = str(uuid.uuid4())
        document = {
            'schema': 'bookrename.progress/v1',
            'appBundleID': 'org.bookrename.progresslab',
            'instanceID': instance,
            'requestID': request_id,
            'capturedAt': now,
            'book': {'bookID': str(uuid.uuid4()), 'relativePath': 'Test/sample.wav',
                     'positionSeconds': 12.5, 'durationSeconds': 60, 'finished': False},
        }
        result = self.reader().validate_response(json.dumps(document).encode(), request_id,
                                                  now - 1, now, instance)
        self.assertEqual(result['book']['positionSeconds'], 12.5)
        self.assertEqual(result['instanceID'], instance)

    def test_invalid_identity_time_or_state_is_rejected(self):
        import copy
        request_id, instance, book_id = (str(uuid.uuid4()) for _ in range(3))
        base: dict[str, Any] = {'schema': 'bookrename.progress/v1', 'appBundleID': 'org.bookrename.progresslab',
                'requestID': request_id, 'instanceID': instance, 'capturedAt': 1001,
                'book': {'bookID': book_id, 'relativePath': 'Test/sample.wav',
                         'positionSeconds': 3.5, 'durationSeconds': 60, 'finished': False}}
        cases = [('schema', 'wrong'), ('appBundleID', 'another.app'),
                 ('requestID', str(uuid.uuid4())), ('instanceID', str(uuid.uuid4())),
                 ('capturedAt', 900), ('capturedAt', 1100), ('capturedAt', True),
                 ('book.positionSeconds', -1), ('book.positionSeconds', 100),
                 ('book.positionSeconds', float('nan')), ('book.positionSeconds', True),
                 ('book.durationSeconds', 0), ('book.finished', 'false'),
                 ('book.bookID', 'not-uuid'), ('book.relativePath', '../private.sqlite')]
        for field, value in cases:
            with self.subTest(field=field, value=str(value)):
                document = copy.deepcopy(base)
                if field.startswith('book.'):
                    document['book'][field.split('.')[1]] = value
                else:
                    document[field] = value
                with self.assertRaises(ValueError):
                    self.reader().validate_response(json.dumps(document).encode(), request_id, 1000, 1002, instance)

    def test_duplicate_keys_and_oversize_are_rejected(self):
        m = self.reader()
        request_id = str(uuid.uuid4())
        data = {'schema': 'bookrename.progress/v1', 'appBundleID': 'org.bookrename.progresslab',
                'requestID': request_id, 'instanceID': str(uuid.uuid4()), 'capturedAt': 1001,
                'book': {'bookID': str(uuid.uuid4()), 'relativePath': 'Test/sample.wav',
                         'positionSeconds': 3.5, 'durationSeconds': 60, 'finished': False}}
        valid = json.dumps(data).encode()
        with self.assertRaises(ValueError):
            m.validate_response(b'{"schema":"wrong",' + valid[1:], request_id, 1000, 1002)
        with self.assertRaises(ValueError):
            m.validate_response(valid + b' ' * 65537, request_id, 1000, 1002)

    def test_huge_numeric_state_is_rejected_as_a_contract_error(self):
        request_id = str(uuid.uuid4())
        data = {'schema': 'bookrename.progress/v1', 'appBundleID': 'org.bookrename.progresslab',
                'requestID': request_id, 'instanceID': str(uuid.uuid4()), 'capturedAt': 1001,
                'book': {'bookID': str(uuid.uuid4()), 'relativePath': 'Test/sample.wav',
                         'positionSeconds': 10 ** 500, 'durationSeconds': 60, 'finished': False}}
        with self.assertRaises(ValueError):
            self.reader().validate_response(json.dumps(data).encode(), request_id, 1000, 1002)


if __name__ == '__main__':
    unittest.main()
