import importlib.util
import json
import time
import unittest
import uuid
from pathlib import Path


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


if __name__ == '__main__':
    unittest.main()
