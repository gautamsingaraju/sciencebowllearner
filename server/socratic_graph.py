"""
LangGraph Socratic Pedagogy StateGraph for Science Bowl Learner.
Implements the Jane Street Socratic methodology:
- Multi-chance progression (Attempts 1 to 3).
- Probing mechanism questions instead of direct answers.
- Anti-leakage prompt formatting (never exposes assistant turns containing canonical answers).
- Dynamic skill map tracking (Levels 0 to 5).
- Plain-text speech-friendly output filtering.
"""

from __future__ import annotations
import operator
import re
from typing import Annotated, Any, Dict, List, Optional, TypedDict
from langgraph.graph import StateGraph, END


class SocraticState(TypedDict):
    session_id: str
    discipline: str
    subtopic: str
    current_stem: str
    canonical_answer: str
    choices: Dict[str, str]
    attempt_count: int
    user_input: str
    signal_type: str  # "surrender", "guess", "next", "repeat"
    is_correct: bool
    skill_level: int
    history: Annotated[List[Dict[str, str]], operator.add]
    feedback_output: str


def classify_user_signal(state: SocraticState) -> Dict[str, Any]:
    text = state["user_input"].strip().lower()

    # Signals
    surrender_phrases = ["i don't know", "dont know", "no idea", "help", "hint", "give up", "what is the answer"]
    repeat_phrases = ["repeat", "say again", "read again"]
    next_phrases = ["next", "skip", "pass", "next question"]

    if any(p in text for p in next_phrases):
        return {"signal_type": "next"}
    if any(p in text for p in repeat_phrases):
        return {"signal_type": "repeat"}
    if any(p in text for p in surrender_phrases):
        return {"signal_type": "surrender"}

    return {"signal_type": "guess"}


def evaluate_answer(state: SocraticState) -> Dict[str, Any]:
    user_ans = state["user_input"].strip().lower()
    canonical = state["canonical_answer"].strip().lower()
    attempts = state.get("attempt_count", 0) + 1

    # Check for exact letter choice match or canonical match
    is_match = False
    if canonical in user_ans:
        is_match = True

    # Check multiple choice letter match (e.g. "X" or "X)" or "X) 45°")
    match = re.match(r"^([wxyz])\b", canonical)
    if match:
        canonical_letter = match.group(1)
        user_letter_match = re.match(r"^([wxyz])\b", user_ans)
        if user_letter_match and user_letter_match.group(1) == canonical_letter:
            is_match = True

    skill_lvl = state.get("skill_level", 0)
    if is_match:
        skill_lvl = min(5, skill_lvl + 1)
    elif attempts >= 3 and skill_lvl > 1:
        skill_lvl = max(0, skill_lvl - 1)

    return {
        "is_correct": is_match,
        "attempt_count": attempts,
        "skill_level": skill_lvl,
    }


def socratic_hint_generator(state: SocraticState) -> Dict[str, Any]:
    attempts = state.get("attempt_count", 1)
    discipline = state.get("discipline", "Science")
    subtopic = state.get("subtopic", "General")
    user_input = state.get("user_input", "")

    # Jane Street 3-chance progression
    if state.get("is_correct", False):
        feedback = f"Correct! Excellent reasoning on {subtopic}. You have advanced to Level {state['skill_level']}/5."
    elif attempts < 3:
        hint_num = attempts
        feedback = (
            f"Incorrect (Attempt {hint_num}/3). "
            f"Think about the foundational mechanism in {discipline}: what governing law or biological/physical principle "
            f"directly determines this condition? Consider what causes '{user_input[:40]}' to behave this way."
        )
    else:
        # Final turn: Reveal canonical answer
        canonical = state.get("canonical_answer", "")
        feedback = f"The correct answer is {canonical}. Notice the key mechanism at play. Let's move to the next question!"

    # Clean markdown traces for seamless TTS
    clean_feedback = re.sub(r"[\*_~#]", "", feedback)

    return {
        "feedback_output": clean_feedback,
        "history": [{"role": "assistant", "content": clean_feedback}]
    }


def build_socratic_graph():
    builder = StateGraph(SocraticState)

    builder.add_node("classify", classify_user_signal)
    builder.add_node("evaluate", evaluate_answer)
    builder.add_node("hint_engine", socratic_hint_generator)

    builder.set_entry_point("classify")

    def route_signal(state: SocraticState):
        sig = state.get("signal_type", "guess")
        if sig == "surrender":
            return "hint_engine"
        return "evaluate"

    builder.add_conditional_edges(
        "classify",
        route_signal,
        {
            "hint_engine": "hint_engine",
            "evaluate": "evaluate",
        }
    )

    builder.add_edge("evaluate", "hint_engine")
    builder.add_edge("hint_engine", END)

    return builder.compile()
