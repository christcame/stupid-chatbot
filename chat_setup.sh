#!/usr/bin/env bash
set -e

# === CONFIG ===
GIT_REPO_NAME="stupid-chatbot"
WORKER_NAME="stupid-chatbot-api"
USER_NAME=$(gh api user --jq .login)
MODEL_NAME="grok-3"

echo "🌈 Bootstrapping full chatbot + dashboard pipeline ..."

# --- Create or reuse repo ---
if gh repo view "$USER_NAME/$GIT_REPO_NAME" >/dev/null 2>&1; then
  echo "🗂️ Repo already exists: $USER_NAME/$GIT_REPO_NAME"
else
  gh repo create "$GIT_REPO_NAME" --public -y
fi
# cd "$GIT_REPO_NAME" || mkdir "$GIT_REPO_NAME" && cd "$GIT_REPO_NAME"

# --- UI files ---
cat > index.html <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Salty’s xAI Chatbot</title>
  <link rel="stylesheet" href="style.css" />
</head>
<body>
  <div class="chat-container">
    <h1>💬 Salty's xAI Companion</h1>
    <div id="chat-box"></div>
    <div class="input-row">
      <input id="user-input" type="text" placeholder="Type something…" />
      <button id="send-btn">Send</button>
    </div>
    <p><a href="dashboard.html" target="_blank">🪄 Worker Dashboard</a></p>
  </div>
  <script type="module" src="script.js"></script>
</body>
</html>
EOF

cat > style.css <<'EOF'
body {
  background: linear-gradient(135deg,#7f00ff,#e100ff);
  font-family: "Segoe UI",sans-serif;
  display:flex;justify-content:center;align-items:center;
  height:100vh;margin:0;color:#fff;
}
.chat-container{background:rgba(255,255,255,0.1);backdrop-filter:blur(8px);
  border-radius:16px;width:400px;max-width:95vw;padding:20px;
  box-shadow:0 0 20px rgba(255,255,255,0.2);}
#chat-box{height:400px;overflow-y:auto;margin-bottom:10px;background:rgba(0,0,0,0.1);
  border-radius:10px;padding:10px;}
.message{margin:8px 0;padding:10px 14px;border-radius:12px;max-width:80%;word-wrap:break-word;}
.user{background:rgba(0,255,255,0.3);}
.bot{background:rgba(255,255,255,0.2);}
.input-row{display:flex;gap:8px;}
#user-input{flex:1;padding:10px;border-radius:8px;border:none;outline:none;}
#send-btn{padding:10px 16px;border:none;border-radius:8px;background:#ff6ec7;color:#fff;
  cursor:pointer;font-weight:bold;}
#send-btn:hover{background:#ff85d2;}
EOF

cat > script.js <<'EOF'
const API_URL = ""; // Will be filled in later
document.getElementById("send-btn").addEventListener("click", async () => {
  const inp=document.getElementById("user-input")
  const txt=inp.value.trim()
  if(!txt)return
  append("user",txt)
  inp.value=""
  append("bot","Thinking...")
  const r=await fetch(API_URL+"/chat",{method:"POST",
    headers:{"Content-Type":"application/json"},
    body:JSON.stringify({message:txt})})
  const d=await r.json()
  updateLastBot(d.reply||"(no response)")
})
function append(role,msg){const box=document.getElementById("chat-box");
  const e=document.createElement("div");
  e.classList.add("message",role);
  e.textContent=msg;box.appendChild(e);
  box.scrollTop=box.scrollHeight;}
function updateLastBot(t){const b=document.getElementById("chat-box");
  const msgs=b.querySelectorAll(".bot");
  msgs[msgs.length-1].textContent=t;}
EOF

# --- Dashboard HTML ---
cat > dashboard.html <<'EOF'
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>xAI Worker Dashboard</title>
<style>
body{font-family:sans-serif;background:#111;color:#eee;padding:40px}
.card{background:#222;border-radius:10px;padding:20px;margin-bottom:20px}
h1{color:#ff6ec7}
</style>
</head>
<body>
  <h1>☁️ Worker Dashboard</h1>
  <div class="card" id="stats">
    Fetching data from Worker...
  </div>
  <script>
  fetch("./worker-meta.json")
    .then(r=>r.json())
    .then(d=>{
      document.getElementById('stats').innerHTML=`
        <b>Worker URL:</b> <a href="${d.url}" style="color:#6cf">${d.url}</a><br>
        <b>Build ID:</b> ${d.build}<br>
        <b>Uptime:</b> ${d.uptime}s<br>
        <b>Last Checked:</b> ${new Date().toLocaleTimeString()}`
    }).catch(()=>{document.getElementById('stats').textContent="Unable to load meta."})
  </script>
</body>
</html>
EOF

git init
git add .
git commit -m "🎨 Initial chatbot with dashboard"
git branch -M main
git push -u origin main || true

gh api repos/"$USER_NAME"/"$GIT_REPO_NAME"/pages --method PUT -F source='{"branch":"main","path":"/"}' >/dev/null

# --- Worker creation ---
mkdir -p ../$WORKER_NAME
cd ../$WORKER_NAME
wrangler init --yes --type javascript $WORKER_NAME >/dev/null
cd $WORKER_NAME

cat > src/index.js <<EOF
import OpenAI from "openai";
let start = Date.now();
export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === "/chat") {
      try {
        const { message } = await request.json();
        const openai = new OpenAI({
          apiKey: env.XAI_API_KEY,
          baseURL: "https://api.x.ai/v1",
        });
        const c = await openai.chat.completions.create({
          model: "$MODEL_NAME",
          messages:[
            {role:"system",content:"You are playful and concise."},
            {role:"user",content:message}],
        });
        return Response.json({reply:c.choices[0].message.content});
      } catch(e){ return Response.json({error:e.message},{status:500}); }
    }
    if (pathname === "/meta") {
      return Response.json({
        url: env.WORKER_URL,
        build: env.BUILD_ID,
        uptime: Math.floor((Date.now()-start)/1000)
      });
    }
    return new Response("xAI Worker live", {status:200});
  }
};
EOF

cat > wrangler.toml <<EOF
name = "$WORKER_NAME"
main = "src/index.js"
compatibility_date = "$(date +%Y-%m-%d)"
[vars]
BUILD_ID = "$(date +%s)"
WORKER_URL = ""
EOF

echo "🔑 Enter your xAI API key:"
read -rs XAI_KEY && echo
echo "$XAI_KEY" | wrangler secret put XAI_API_KEY
WORKER_URL=$(wrangler deploy --silent | grep "https://" | head -1 | awk '{print $NF}')
echo "✅ Worker deployed at: $WORKER_URL"

# Update Worker URL variable
wrangler secret put WORKER_URL <<<"$WORKER_URL" >/dev/null

# --- Link frontend ---
cd ../../$GIT_REPO_NAME
sed -i.bak "s|const API_URL = .*|const API_URL = \"$WORKER_URL\";|" script.js
git add script.js
git commit -m "🔗 Link frontend to Worker $WORKER_URL"
git push

# --- Worker meta updater action ---
mkdir -p .github/workflows
cat > .github/workflows/update-dashboard.yml <<'EOF'
name: Refresh Worker Dashboard
on:
  schedule:
    - cron: "0 * * * *"
  workflow_dispatch:

jobs:
  fetch-meta:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Get Worker meta
        run: |
          curl -sf "$WORKER_URL/meta" -o worker-meta.json || echo '{}' > worker-meta.json
      - name: Commit Update
        run: |
          git config user.name "github-actions"
          git config user.email "actions@github.com"
          git add worker-meta.json
          git commit -m "⏲ update worker meta" || exit 0
          git push
EOF

git add .github/workflows/update-dashboard.yml
git commit -m "🪄 Add dashboard updater workflow"
git push

echo "🌈 Done!"
echo "Frontend:  https://$USER_NAME.github.io/$GIT_REPO_NAME"
echo "Dashboard: https://$USER_NAME.github.io/$GIT_REPO_NAME/dashboard.html"
echo "Worker:    $WORKER_URL"
echo
echo "💡 The dashboard auto-refreshes hourly via GitHub Actions."
