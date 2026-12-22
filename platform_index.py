import json, sys
p=sys.argv[1]
with open(p) as f:
    index=json.load(f)
index["manifests"][0]["platform"]={"os":"linux","architecture":"amd64"}
with open(p,"w") as f:
    json.dump(index,f)
