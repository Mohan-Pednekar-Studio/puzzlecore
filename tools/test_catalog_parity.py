import copy
import hashlib
import json
import unittest
from check_catalog_parity import check,unique_object

def data():
    engine={"schemaVersion":1,"families":[dict(id="x",recipeVersion=2,qualifiedBands=["beginner","easy"],renderer="numberGrid",routes=[]),dict(id="y",recipeVersion=2,qualifiedBands=["beginner"],renderer="markGrid",routes=[])]}
    raw=json.dumps(engine,sort_keys=True).encode()
    manifest=dict(schemaVersion=1,product="game",profile="internal",requiredPlatforms=["ios","android","web"],engineRevision="a"*40,families=[dict(id="x",bands="qualified")])
    reports=[dict(schemaVersion=1,product="game",profile="internal",platform=p,engineRevision="a"*40,engineDescriptorSHA256=hashlib.sha256(raw).hexdigest(),families=[dict(id="x",bands=["beginner","easy"])]) for p in manifest["requiredPlatforms"]]
    return raw,engine,manifest,reports

def baseline(missing):
    return dict(schemaVersion=1,product="game",profile="internal",requiredPlatforms=["ios","android","web"],
                expectedPairs=[dict(platform=p,id="x",band=b) for p in ["ios","android","web"] for b in ["beginner","easy"]],
                allowedGaps=missing)

class Parity(unittest.TestCase):
    def test_full(self):
        r=check(*data())
        self.assertEqual(r["expected"],6);self.assertEqual(r["covered"],6);self.assertEqual(r["newGaps"],[])
    def test_missing_without_baseline(self):
        raw,e,m,reports=data()
        self.assertEqual(len(check(raw,e,m,reports[:2])["newGaps"]),2)
    def test_existing_gaps_only(self):
        raw,e,m,reports=data()
        gaps=[dict(platform="web",id="x",band=b) for b in ["beginner","easy"]]
        base=baseline(gaps)
        self.assertEqual(check(raw,e,m,reports[:2],base)["newGaps"],[])
        m["families"].append(dict(id="y",bands="qualified"))
        self.assertEqual(len(check(raw,e,m,reports[:2],base)["newGaps"]),3)
    def test_fails_closed(self):
        for label,index,field,value in [
            ("wrong hash",0,"engineDescriptorSHA256","0"*64),("wrong linked engine",0,"engineRevision","b"*40),("wrong product",0,"product","other"),
            ("wrong profile",0,"profile","public"),("unknown platform",0,"platform","tv"),
            ("duplicate platform",1,"platform","ios"),("over-admission",0,"families",[dict(id="y",bands=["beginner"])]),
            ("unknown engine family",0,"families",[dict(id="notInEngine",bands=["beginner"])]),("wildcard actual coverage",0,"families",[dict(id="x",bands="qualified")]),
            ("duplicate family",0,"families",[dict(id="x",bands=["beginner"]),dict(id="x",bands=["beginner"])]),
            ("unknown band",0,"families",[dict(id="x",bands=["expert"])]),
        ]:
            raw,e,m,reports=data();reports[index][field]=value
            with self.subTest(label=label),self.assertRaises(ValueError):check(raw,e,m,reports)
    def test_cannot_remove_existing_target_or_platform(self):
        raw,e,m,reports=data();m["families"][0]["bands"]=["beginner"]
        for report in reports:report["families"]=[dict(id="x",bands=["beginner"])]
        with self.assertRaisesRegex(ValueError,"removed"):check(raw,e,m,reports,baseline([]))
        raw,e,m,reports=data();m["requiredPlatforms"].remove("web")
        with self.assertRaisesRegex(ValueError,"platform set drift"):check(raw,e,m,reports[:2],baseline([]))
    def test_protected_previous_target_includes_later_additions(self):
        raw,e,m,reports=data()
        prior=copy.deepcopy(m);prior["families"].append(dict(id="y",bands="qualified"))
        with self.assertRaisesRegex(ValueError,"protected admitted"):check(raw,e,m,reports,previous=(raw,e,prior,[]))
        prior=copy.deepcopy(m);prior["requiredPlatforms"].append("tv")
        with self.assertRaisesRegex(ValueError,"protected required platform"):check(raw,e,m,reports,previous=(raw,e,prior,[]))
    def test_previous_verified_coverage_cannot_regress_even_with_baseline(self):
        raw,e,m,reports=data()
        prior=copy.deepcopy(reports)
        gaps=[dict(platform="web",id="x",band=b) for b in ["beginner","easy"]]
        with self.assertRaisesRegex(ValueError,"coverage regressed"):
            check(raw,e,m,reports[:2],baseline(gaps),previous=(raw,e,m,prior))
    def test_no_duplicate_json_keys(self):
        with self.assertRaises(ValueError):unique_object([("id",1),("id",2)])
if __name__=="__main__":unittest.main()
