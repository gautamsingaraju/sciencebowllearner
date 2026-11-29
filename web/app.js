// Science Bowl Socratic Learner Client
let currentQuestion = null;
let currentTaxonomy = {};
let sessionId = "session_" + Math.random().toString(36).substring(2, 9);
let recognition = null;
let isRecording = false;

let audioPlayer = null;
let kokoroActive = false;

async function checkTTSStatus() {
  const pill = document.getElementById("tts-status-pill");
  try {
    const res = await fetch("/api/tts/status");
    const data = await res.json();
    if (data.kokoro_available) {
      kokoroActive = true;
      pill.textContent = "🎙️ Kokoro-82M Neural Active";
      pill.style.background = "#065f46";
      pill.style.color = "#a7f3d0";
    } else {
      kokoroActive = false;
      pill.textContent = "Browser Speech Active (Kokoro weights optional)";
    }
  } catch {
    kokoroActive = false;
    pill.textContent = "Browser Speech API";
  }
}

async function init() {
  await loadTaxonomy();
  await loadModels();
  await checkTTSStatus();
  setupVoiceRecognition();
  setupEventListeners();
}

async function loadModels() {
  const select = document.getElementById("model-select");
  const subtext = document.getElementById("model-status-subtext");
  try {
    const res = await fetch("/api/models");
    const data = await res.json();
    select.innerHTML = "";

    data.available_models.forEach(m => {
      const opt = document.createElement("option");
      opt.value = m.id;
      opt.textContent = m.name;
      if (data.active_model && m.id === data.active_model.id) {
        opt.selected = true;
      }
      select.appendChild(opt);
    });

    const active = data.active_model;
    if (active) {
      subtext.textContent = active.description || `Using ${active.source}`;
    }

    select.onchange = async () => {
      const chosenId = select.value;
      const resp = await fetch("/api/models/select", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ model_id: chosenId })
      });
      const resJson = await resp.json();
      if (resJson.active_model) {
        subtext.textContent = resJson.active_model.description;
      }
    };
  } catch (err) {
    subtext.textContent = "Offline Mock Mode Active";
  }
}

async function loadTaxonomy() {
  try {
    const res = await fetch("/api/taxonomy");
    currentTaxonomy = await res.json();
    const discSelect = document.getElementById("discipline-select");
    discSelect.innerHTML = "";
    
    Object.keys(currentTaxonomy).sort().forEach(disc => {
      const opt = document.createElement("option");
      opt.value = disc;
      opt.textContent = disc;
      discSelect.appendChild(opt);
    });

    populateTopics();
  } catch (e) {
    console.error("Failed to load taxonomy:", e);
  }
}

function populateTopics() {
  const disc = document.getElementById("discipline-select").value;
  const topicSelect = document.getElementById("topic-select");
  topicSelect.innerHTML = '<option value="">All Topics</option>';
  
  if (currentTaxonomy[disc]) {
    Object.keys(currentTaxonomy[disc]).sort().forEach(top => {
      const opt = document.createElement("option");
      opt.value = top;
      opt.textContent = top;
      topicSelect.appendChild(opt);
    });
  }
}

async function drawQuestion() {
  const disc = document.getElementById("discipline-select").value;
  const topic = document.getElementById("topic-select").value;
  const tier = document.getElementById("tier-select").value;

  const url = new URL("/api/questions/random", window.location.origin);
  if (disc) url.searchParams.set("discipline", disc);
  if (topic) url.searchParams.set("subtopic", topic);
  if (tier) url.searchParams.set("tier", tier);

  try {
    const res = await fetch(url);
    if (!res.ok) throw new Error("No question found");
    currentQuestion = await res.json();
    sessionId = "session_" + Math.random().toString(36).substring(2, 9);
    renderQuestion(currentQuestion);

    if (document.getElementById("auto-read-toggle").checked) {
      speakText(currentQuestion.stem);
    }
  } catch (err) {
    alert("Error fetching question: " + err.message);
  }
}

function renderQuestion(q) {
  document.getElementById("q-discipline-badge").textContent = q.discipline;
  document.getElementById("q-type-badge").textContent = (q.type || "Toss-Up").replace("_", " ").toUpperCase();
  document.getElementById("q-format-badge").textContent = (q.format || "Short Answer").replace("_", " ");
  document.getElementById("q-tier-badge").textContent = (q.tier || "Rd 1-5").replace("_", " ");
  
  const stemEl = document.getElementById("question-stem");
  stemEl.textContent = q.stem;

  const choiceGrid = document.getElementById("multiple-choice-grid");
  choiceGrid.innerHTML = "";
  if (q.choices && Object.keys(q.choices).length > 0) {
    choiceGrid.style.display = "grid";
    ["W", "X", "Y", "Z"].forEach(key => {
      if (q.choices[key]) {
        const btn = document.createElement("button");
        btn.className = "choice-btn";
        btn.innerHTML = `<strong>${key})</strong> ${escapeHTML(q.choices[key])}`;
        btn.onclick = () => submitAnswer(key + ") " + q.choices[key]);
        choiceGrid.appendChild(btn);
      }
    });
  } else {
    choiceGrid.style.display = "none";
  }

  // Trigger KaTeX render for math formulas
  if (window.renderMathInElement) {
    renderMathInElement(stemEl, {
      delimiters: [
        {left: '$$', right: '$$', display: true},
        {left: '$', right: '$', display: false}
      ]
    });
  }
}

async function sendUserMessage() {
  const input = document.getElementById("chat-input");
  const msg = input.value.trim();
  if (!msg) return;

  input.value = "";
  appendBubble("user", msg);

  const disc = document.getElementById("discipline-select").value;
  const topic = document.getElementById("topic-select").value;

  try {
    const res = await fetch("/api/chat", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        session_id: sessionId,
        message: msg,
        discipline: disc,
        subtopic: topic || "General",
        canonical_answer: currentQuestion ? (currentQuestion.back || "") : "",
        stem: currentQuestion ? (currentQuestion.stem || "") : ""
      })
    });

    const data = await res.json();
    appendBubble("assistant", data.reply);
    updateSkillMap(data.skill_map);

    if (document.getElementById("auto-read-toggle").checked) {
      speakText(data.reply);
    }
  } catch (e) {
    appendBubble("assistant", "Error communicating with Socratic model: " + e.message);
  }
}

function submitAnswer(ans) {
  document.getElementById("chat-input").value = ans;
  sendUserMessage();
}

function appendBubble(role, text) {
  const history = document.getElementById("dialogue-history");
  const bubble = document.createElement("div");
  bubble.className = `chat-bubble ${role}`;
  bubble.innerHTML = `<strong>${role === 'user' ? 'You' : 'Socratic Tutor'}:</strong> ${escapeHTML(text)}`;
  history.appendChild(bubble);
  history.scrollTop = history.scrollHeight;
}

function updateSkillMap(map) {
  const bars = document.getElementById("skill-bars");
  if (!map || Object.keys(map).length === 0) return;

  bars.innerHTML = "";
  for (const [subtopic, state] of Object.entries(map)) {
    const row = document.createElement("div");
    row.className = "skill-row";
    const pct = (state.level / 5) * 100;
    row.innerHTML = `
      <div class="skill-name">${escapeHTML(subtopic)} (Lvl ${state.level}/5)</div>
      <div class="progress-bar"><div class="progress-fill" style="width: ${pct}%"></div></div>
    `;
    bars.appendChild(row);
  }
}

async function speakText(text) {
  const clean = text.replace(/<think>[\s\S]*?<\/think>/g, '').replace(/[\*_~#]/g, '').trim();
  if (!clean) return;

  const speed = parseFloat(document.getElementById("speech-speed").value || "1.0");

  // 1. Try Kokoro Neural TTS first if active
  if (kokoroActive) {
    try {
      if (audioPlayer) {
        audioPlayer.pause();
        audioPlayer = null;
      }
      const res = await fetch("/api/tts", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text: clean, speed: speed, voice: "af_sarah" })
      });
      const data = await res.json();
      if (data.success && data.audio_url) {
        audioPlayer = new Audio(data.audio_url);
        await audioPlayer.play();
        return;
      }
    } catch (e) {
      console.warn("Kokoro TTS playback failed, falling back to Web Speech:", e);
    }
  }

  // 2. Fallback to Browser SpeechSynthesis
  if (!window.speechSynthesis) return;
  window.speechSynthesis.cancel();
  const utterance = new SpeechSynthesisUtterance(clean);
  utterance.rate = speed;
  window.speechSynthesis.speak(utterance);
}

function setupVoiceRecognition() {
  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  const micBtn = document.getElementById("btn-mic");
  if (!SpeechRec) {
    if (micBtn) micBtn.style.display = "none";
    return;
  }

  recognition = new SpeechRec();
  recognition.continuous = false;
  recognition.interimResults = false;

  recognition.onresult = (evt) => {
    const transcript = evt.results[0][0].transcript;
    document.getElementById("chat-input").value = transcript;
    sendUserMessage();
  };

  recognition.onend = () => {
    isRecording = false;
    micBtn.classList.remove("active");
  };

  if (micBtn) {
    micBtn.onclick = () => {
      if (!isRecording) {
        recognition.start();
        isRecording = true;
        micBtn.classList.add("active");
      } else {
        recognition.stop();
      }
    };
  }
}

function setupEventListeners() {
  document.getElementById("discipline-select").onchange = populateTopics;
  document.getElementById("btn-next-question").onclick = drawQuestion;
  document.getElementById("btn-send").onclick = sendUserMessage;
  document.getElementById("chat-input").onkeydown = (e) => {
    if (e.key === "Enter") sendUserMessage();
  };
  document.getElementById("btn-speak-q").onclick = () => {
    if (currentQuestion) speakText(currentQuestion.stem);
  };
  document.getElementById("speech-speed").oninput = (e) => {
    document.getElementById("speed-val").textContent = e.target.value + "x";
  };
}

function escapeHTML(str) {
  return String(str)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}

window.addEventListener("DOMContentLoaded", init);
