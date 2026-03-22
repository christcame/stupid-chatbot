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
