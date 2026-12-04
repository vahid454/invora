import importlib.util
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('licensing_config',ROOT/'scripts/configure-invora-licensing.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
class ConfigTests(unittest.TestCase):
 def test_owner_allowlist_and_gateway_policy_roundtrip(self):
  data={'enabled':True,'annualPricePaise':49900,'freeOwnerEmails':['vahidmansuri702@gmail.com','vahidmansuri022@gmail.com'],'mode':'setup','existingGraceUntilUtc':'2026-12-18T04:17:12.824209Z'}
  self.assertEqual({k:module.decode_field(module.fields(v)) for k,v in data.items()},data)
 def test_empty_nested_arrays_are_preserved(self):
  value={'emails':[],'nested':{'active':False,'value':None}}
  self.assertEqual(module.decode_field(module.fields(value)),value)
if __name__=='__main__':unittest.main()
