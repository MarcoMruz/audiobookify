import json,os,sys,urllib.request
KEY=json.load(open(os.path.expanduser('~/.claude.json')))['mcpServers']['stitch']['headers']['X-Goog-Api-Key']
def call(name,args,timeout=900):
    body=json.dumps({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":args}}).encode()
    req=urllib.request.Request("https://stitch.googleapis.com/mcp",data=body,headers={"X-Goog-Api-Key":KEY,"Content-Type":"application/json","Accept":"application/json, text/event-stream"})
    r=json.load(urllib.request.urlopen(req,timeout=timeout))
    return r
if __name__=="__main__":
    print(json.dumps(call(sys.argv[1],json.loads(sys.argv[2])),ensure_ascii=False)[:3000])
