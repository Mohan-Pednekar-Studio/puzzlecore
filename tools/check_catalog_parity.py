#!/usr/bin/env python3
"""Compare catalog intent with actual platform-emitted coverage. No engine rules."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

BANDS = {"beginner", "easy", "medium", "hard", "expert"}
MAX_BYTES = 1_048_576
TOKEN = re.compile(r"^[A-Za-z][A-Za-z0-9_-]{0,79}$")
HASH = re.compile(r"^[0-9a-f]{64}$")
REVISION = re.compile(r"^[0-9a-f]{40}$")

def require(condition, message):
    if not condition:
        raise ValueError(message)

def unique_object(items):
    result = {}
    for k, v in items:
        require(k not in result, f"duplicate JSON key: {k}")
        result[k] = v
    return result

def load(path):
    data = Path(path).read_bytes()
    require(0 < len(data) <= MAX_BYTES, f"invalid JSON byte length: {path}")
    value = json.loads(data.decode("utf-8"), object_pairs_hook=unique_object,
                       parse_constant=lambda _: (_ for _ in ()).throw(ValueError("non-finite JSON")))
    return data, value

def fields(value, keys, label):
    require(isinstance(value, dict) and set(value) == set(keys), f"invalid {label} fields")
    return value

def version(value):
    require(type(value.get("schemaVersion")) is int and value["schemaVersion"] == 1,
            "unsupported schemaVersion")

def tokens(values, label, allowed=None, empty=False):
    require(isinstance(values, list) and (empty or bool(values)), f"invalid {label}")
    require(all(isinstance(x,str) and TOKEN.fullmatch(x) for x in values), f"invalid {label} ID")
    require(len(set(values)) == len(values), f"duplicate {label}")
    if allowed is not None:
        require(set(values) <= allowed, f"unknown {label}")
    return set(values)

def engine_families(data):
    fields(data, ["schemaVersion","families"], "engine descriptor")
    version(data)
    require(isinstance(data["families"],list) and data["families"], "empty engine")
    families={}
    for item in data["families"]:
        fields(item, ["id","recipeVersion","qualifiedBands","renderer","routes"], "engine family")
        ident=item["id"]
        require(isinstance(ident,str) and TOKEN.fullmatch(ident) and ident not in families, "invalid or duplicate engine ID")
        require(type(item["recipeVersion"]) is int and item["recipeVersion"]>0, "invalid engine recipe")
        families[ident]=tokens(item["qualifiedBands"], "qualified bands", BANDS, empty=True)
    return families

def family_pairs(items, known, allow_empty=False, allow_qualified=True):
    require(isinstance(items,list) and (allow_empty or items), "missing families")
    seen=set();pairs=set()
    for item in items:
        fields(item,["id","bands"],"family selection")
        ident=item["id"]
        require(isinstance(ident,str) and ident in known and ident not in seen, "unknown or duplicate family")
        seen.add(ident)
        if item["bands"]=="qualified":
            require(allow_qualified,"platform coverage must enumerate actual supported bands")
            selected=known[ident]
        else:
            selected=tokens(item["bands"],"bands",known[ident])
        require(bool(selected), "family has no qualified band")
        pairs.update((ident,band) for band in selected)
    return pairs

def triples(items, platforms, label):
    require(isinstance(items,list), f"invalid {label}")
    result=set()
    for item in items:
        fields(item,["platform","id","band"],label)
        p,k,b=item["platform"],item["id"],item["band"]
        require(isinstance(p,str) and p in platforms and isinstance(k,str) and TOKEN.fullmatch(k)
                and isinstance(b,str) and b in BANDS, f"invalid {label} entry")
        key=(p,k,b)
        require(key not in result, f"duplicate {label}")
        result.add(key)
    return result

def manifest_contract(manifest, known):
    fields(manifest,["schemaVersion","product","profile","requiredPlatforms","engineRevision","families"],"manifest")
    version(manifest)
    product,profile=manifest["product"],manifest["profile"]
    require(all(isinstance(x,str) and TOKEN.fullmatch(x) for x in [product,profile]),"invalid product/profile")
    require(isinstance(manifest["engineRevision"],str) and REVISION.fullmatch(manifest["engineRevision"]), "invalid engine revision")
    platforms=tokens(manifest["requiredPlatforms"],"required platforms")
    target=family_pairs(manifest["families"], known)
    return product,profile,platforms,target

def report_coverage(reports, known, manifest, product, profile, platforms, target, digest):
    seen=set();covered=set()
    for report in reports:
        fields(report,["schemaVersion","product","profile","platform","engineRevision","engineDescriptorSHA256","families"],"platform report")
        version(report)
        p=report["platform"]
        require(report["product"]==product and report["profile"]==profile,"cross-product/profile report")
        require(isinstance(p,str) and p in platforms and p not in seen,"unknown or duplicate platform report")
        seen.add(p)
        require(report["engineRevision"]==manifest["engineRevision"],"different linked engine revision")
        require(isinstance(report["engineDescriptorSHA256"],str) and HASH.fullmatch(report["engineDescriptorSHA256"])
                and report["engineDescriptorSHA256"]==digest,"stale or different engine descriptor")
        pairs=family_pairs(report["families"],known,allow_empty=True,allow_qualified=False)
        require(pairs <= target,"platform over-admits a family/band outside the selected profile")
        covered.update((p,k,b) for k,b in pairs)
    return covered

def check(engine_bytes, engine, manifest, reports, baseline=None, previous=None):
    known=engine_families(engine)
    digest=hashlib.sha256(engine_bytes).hexdigest()
    product,profile,platforms,target=manifest_contract(manifest,known)
    expected={(p,k,b) for p in platforms for k,b in target}
    if previous is not None:
        prior_bytes,prior_engine,prior_manifest,prior_reports=previous
        prior_known=engine_families(prior_engine)
        old_product,old_profile,old_platforms,old_target=manifest_contract(prior_manifest,prior_known)
        require((old_product,old_profile)==(product,profile),"protected product/profile drift")
        require(old_platforms==platforms,"protected required platform set drift")
        require(old_target<=target,"protected admitted family or band removed")
    covered=report_coverage(reports, known, manifest, product, profile, platforms, target, digest)
    if previous is not None:
        prior_covered=report_coverage(prior_reports, prior_known, prior_manifest,
                                      old_product,old_profile,old_platforms,old_target,
                                      hashlib.sha256(prior_bytes).hexdigest())
        require(prior_covered<=covered,"previously verified platform coverage regressed")
    missing=expected-covered
    allowed=set()
    if baseline is not None:
        fields(baseline,["schemaVersion","product","profile","requiredPlatforms","expectedPairs","allowedGaps"],"migration baseline")
        version(baseline)
        require(baseline["product"]==product and baseline["profile"]==profile,"wrong baseline product/profile")
        require(tokens(baseline["requiredPlatforms"],"baseline platforms")==platforms,"required platform set drift")
        prior=triples(baseline["expectedPairs"],platforms,"prior expected pairs")
        allowed=triples(baseline["allowedGaps"],platforms,"legacy gaps")
        require(prior<=expected,"existing admitted family or band removed")
        require(allowed<=prior,"baseline allows gaps outside original expectation")
    return {"product":product,"profile":profile,"descriptorSHA256":digest,"engineRevision":manifest["engineRevision"],
            "expected":len(expected),"covered":len(covered),
            "missing":[dict(platform=p,id=k,band=b) for p,k,b in sorted(missing)],
            "newGaps":[dict(platform=p,id=k,band=b) for p,k,b in sorted(missing-allowed)]}

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--engine",required=True)
    parser.add_argument("--manifest",required=True)
    parser.add_argument("--report",action="append",default=[])
    parser.add_argument("--baseline")
    parser.add_argument("--previous-engine")
    parser.add_argument("--previous-manifest")
    parser.add_argument("--previous-report",action="append",default=[])
    args=parser.parse_args()
    try:
        raw,engine=load(args.engine)
        _,manifest=load(args.manifest)
        reports=[load(path)[1] for path in args.report]
        baseline=load(args.baseline)[1] if args.baseline else None
        require(bool(args.previous_engine)==bool(args.previous_manifest),"both protected previous inputs required together")
        require(not args.previous_report or args.previous_engine,"protected previous reports need previous engine/manifest")
        previous=None
        if args.previous_engine:
            prior_raw,prior_engine=load(args.previous_engine)
            previous=(prior_raw,prior_engine,load(args.previous_manifest)[1],[load(path)[1] for path in args.previous_report])
        result=check(raw,engine,manifest,reports,baseline,previous)
        print(json.dumps(result,sort_keys=True,indent=2))
        return 1 if result["newGaps"] else 0
    except (OSError,ValueError,TypeError) as e:
        print(f"catalog parity: {e}",file=sys.stderr)
        return 2

if __name__=="__main__":
    sys.exit(main())
