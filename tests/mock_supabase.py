# Jednoduchý falošný Supabase (auth + PostgREST) na testovanie klienta.
import json, uuid, time, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs, unquote
KEY="test-anon"
users={}     # email -> {id,password,nickname}
tokens={}    # access -> uid
refresh={}   # refresh -> uid
profiles={}  # uid -> nickname
scores=[]
player_data={}  # uid -> data
uploads=[0]
CONFIRM = "--confirm" in sys.argv
def board():
    agg={}
    for s in scores:
        b=agg.setdefault(s["user_id"],{"user_id":s["user_id"],"nickname":profiles[s["user_id"]],"total_score":0,"games":0,"best_level":0,"best_score":0,"last_played":0})
        b["total_score"]+=s["score"]; b["games"]+=1; b["best_level"]=max(b["best_level"],s["boards"]); b["best_score"]=max(b["best_score"],s["score"]); b["last_played"]=max(b["last_played"],s["t"])
    return sorted(agg.values(), key=lambda r:(-r["total_score"], r["last_played"]))
class H(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def send(self,code,obj=None,headers=None):
        body=b"" if obj is None else json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type","application/json")
        for k,v in (headers or {}).items(): self.send_header(k,v)
        self.send_header("Content-Length",str(len(body))); self.end_headers(); self.wfile.write(body)
    def body(self):
        n=int(self.headers.get("Content-Length",0)); return json.loads(self.rfile.read(n) or b"{}")
    def uid(self):
        a=self.headers.get("Authorization","").replace("Bearer ",""); return tokens.get(a)
    def session(self,uid,email):
        a=str(uuid.uuid4()); r=str(uuid.uuid4()); tokens[a]=uid; refresh[r]=uid
        return {"access_token":a,"refresh_token":r,"expires_in":3600,"user":{"id":uid,"email":email,"user_metadata":{"nickname":profiles[uid]}}}
    def check_key(self):
        if self.headers.get("apikey")!=KEY: self.send(401,{"message":"Invalid API key"}); return False
        return True
    def do_POST(self):
        if not self.check_key(): return
        u=urlparse(self.path); q=parse_qs(u.query); b=self.body()
        if u.path=="/auth/v1/signup":
            if b["email"] in users: return self.send(422,{"msg":"User already registered"})
            if len(b["password"])<6: return self.send(422,{"msg":"Password should be at least 6 characters"})
            nick=b.get("data",{}).get("nickname")
            if nick in profiles.values(): return self.send(500,{"msg":"Database error saving new user"})
            uid=str(uuid.uuid4()); users[b["email"]]={"id":uid,"password":b["password"],"confirmed":not CONFIRM}; profiles[uid]=nick
            if CONFIRM: return self.send(200,{"id":uid,"email":b["email"],"confirmation_sent_at":"now"})
            return self.send(200,self.session(uid,b["email"]))
        if u.path=="/auth/v1/token":
            g=q.get("grant_type",[""])[0]
            if g=="password":
                usr=users.get(b["email"])
                if not usr or usr["password"]!=b["password"]: return self.send(400,{"error":"invalid_grant","error_description":"Invalid login credentials"})
                if not usr["confirmed"]: return self.send(400,{"error_description":"Email not confirmed"})
                return self.send(200,self.session(usr["id"],b["email"]))
            if g=="refresh_token":
                uid=refresh.pop(b["refresh_token"],None)
                if not uid: return self.send(400,{"error_description":"Invalid Refresh Token"})
                email=[e for e,v in users.items() if v["id"]==uid][0]
                return self.send(200,self.session(uid,email))
        if u.path=="/auth/v1/logout": return self.send(204)
        if u.path=="/rest/v1/player_data":
            uid=self.uid()
            if not uid or b.get("user_id")!=uid: return self.send(403,{"message":"new row violates row-level security policy"})
            if "merge-duplicates" not in self.headers.get("Prefer",""): 
                if uid in player_data: return self.send(409,{"message":"duplicate key"})
            # jsonb preusporiada kľúče – napodobníme to zoradením
            player_data[uid]=json.loads(json.dumps(b["data"],sort_keys=True)); uploads[0]+=1
            return self.send(201)
        if u.path=="/rest/v1/scores":
            uid=self.uid()
            if not uid or b.get("user_id")!=uid: return self.send(403,{"message":"new row violates row-level security policy"})
            scores.append({"user_id":uid,"score":b["score"],"boards":b["boards"],"duration_s":b["duration_s"],"t":time.time()})
            return self.send(201)
        self.send(404,{"message":"not found "+u.path})
    def do_GET(self):
        if self.path=="/__uploads": return self.send(200,{"uploads":uploads[0]})
        if not self.check_key(): return
        u=urlparse(self.path); q={k:unquote(v[0]) for k,v in parse_qs(u.query).items()}
        if u.path=="/rest/v1/profiles":
            rows=[{"id":k,"nickname":v} for k,v in profiles.items()]
            if "nickname" in q: rows=[r for r in rows if "eq."+r["nickname"]==q["nickname"]]
            if "id" in q: rows=[r for r in rows if "eq."+r["id"]==q["id"]]
            return self.send(200,rows)
        if u.path=="/rest/v1/player_data":
            uid=self.uid()
            rows=[{"data":player_data[uid]}] if uid and uid in player_data and q.get("user_id")=="eq."+uid else []
            return self.send(200,rows)
        if u.path=="/__uploads":
            return self.send(200,{"uploads":uploads[0]})
        if u.path=="/rest/v1/leaderboard":
            rows=board()
            if "total_score" in q: rows=[r for r in rows if r["total_score"]>int(q["total_score"][3:])]
            if "user_id" in q: rows=[r for r in rows if "eq."+r["user_id"]==q["user_id"]]
            total=len(rows)
            rows=rows[:int(q.get("limit",50))]
            h={"Content-Range":"0-%d/%d"%(len(rows)-1,total) if rows else "*/%d"%total}
            return self.send(200,rows,h)
        self.send(404,{"message":"not found"})
ThreadingHTTPServer(("127.0.0.1",8765),H).serve_forever()
