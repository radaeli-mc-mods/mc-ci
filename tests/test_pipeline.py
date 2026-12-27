import importlib.util, json, os, subprocess, sys, tempfile, unittest
from pathlib import Path
root=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('config',root/'scripts/config.py')
config=importlib.util.module_from_spec(spec); spec.loader.exec_module(config)
rules_spec=importlib.util.spec_from_file_location('rulesets',root/'scripts/rulesets.py')
rules_module=importlib.util.module_from_spec(rules_spec); rules_spec.loader.exec_module(rules_module)
class PipelineTests(unittest.TestCase):
    def test_release_app_cannot_bypass_tag_immutability(self):
        branch, creation, immutable=rules_module.rulesets(42,'ci / result',['Verify without Copycats+'])
        self.assertEqual([r['type'] for r in creation['rules']],['creation'])
        self.assertEqual({r['type'] for r in immutable['rules']},{'update','deletion'})
        self.assertTrue(any(a.get('actor_id')==42 for a in creation['bypass_actors']))
        self.assertFalse(any(a.get('actor_id')==42 for a in immutable['bypass_actors']))
        self.assertEqual([c['context'] for c in branch['rules'][1]['parameters']['required_status_checks']],['ci / result','Verify without Copycats+'])
    def setUp(self): self.data=json.loads((root/'templates/mod-pipeline.json').read_text(encoding='utf-8'))
    def test_example(self): config.validate(self.data)
    def test_duplicate_ids(self):
        self.data['targets'].append(self.data['targets'][0])
        with self.assertRaises(ValueError): config.validate(self.data)
    def test_shell_injection_rejected(self):
        self.data['checks']=['build; echo bad']
        with self.assertRaises(ValueError): config.validate(self.data)
    def test_target_java_must_be_installed(self):
        self.data['targets'][0]['java']=17
        with self.assertRaises(ValueError): config.validate(self.data)
    def outputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'mod-pipeline.json'; path.write_text(json.dumps(self.data),encoding='utf-8')
            env={k:v for k,v in os.environ.items() if k!='GITHUB_OUTPUT'}
            return json.loads(subprocess.run([sys.executable,str(root/'scripts/config.py'),str(path)],check=True,capture_output=True,text=True,env=env).stdout)
    def test_modrinth_is_optional(self):
        outputs=self.outputs()
        self.assertEqual(json.loads(outputs['platforms']),['curseforge'])
        self.assertEqual((outputs['modrinth-project-id'],outputs['modrinth-environment']),('',''))
    def test_modrinth_enabled(self):
        self.data['modrinth']={'projectId':'AABBCCDD','environment':'client_only_server_optional'}
        outputs=self.outputs()
        self.assertEqual(json.loads(outputs['platforms']),['curseforge','modrinth'])
        self.assertEqual((outputs['modrinth-project-id'],outputs['modrinth-environment']),('AABBCCDD','client | server?'))
    def test_invalid_modrinth_rejected(self):
        valid={'projectId':'AABBCCDD','environment':'client_and_server'}
        for change in ({'projectId':'my-mod-slug'},{'projectId':12345678},{'environment':'both'},{'environment':['client_only']},{'releaseType':'beta'}):
            with self.subTest(change):
                self.data['modrinth']={**valid,**change}
                with self.assertRaises(ValueError): config.validate(self.data)
        for value in (None,{},{'projectId':'AABBCCDD'}):
            with self.subTest(value):
                self.data['modrinth']=value
                with self.assertRaises(ValueError): config.validate(self.data)
    def test_schema_lists_the_supported_modrinth_environments(self):
        schema=json.loads((root/'schemas/mod-pipeline.schema.json').read_text(encoding='utf-8'))
        self.assertEqual(schema['properties']['modrinth']['properties']['environment']['enum'],list(config.MODRINTH_ENVIRONMENTS))
    def test_collect_primary_and_exclude_dev(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp); (path/'mod.jar').write_bytes(b'mod'); (path/'mod-dev.jar').write_bytes(b'dev')
            (path/'mod-sources.jar').write_bytes(b'sources'); (path/'mod-javadoc.jar').write_bytes(b'docs')
            subprocess.run([sys.executable,str(root/'scripts/collect-files.py'),json.dumps([str(path/'*.jar')]),str(path/'out')],check=True)
            self.assertEqual(sorted(p.name for p in (path/'out').iterdir()),['mod-javadoc.jar','mod.jar'])
    def test_collect_rejects_multiple_primary(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp); (path/'one.jar').touch(); (path/'two.jar').touch()
            result=subprocess.run([sys.executable,str(root/'scripts/collect-files.py'),json.dumps([str(path/'*.jar')]),str(path/'out')],capture_output=True)
            self.assertNotEqual(result.returncode,0)
if __name__=='__main__': unittest.main()
