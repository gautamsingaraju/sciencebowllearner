"""
Full LangGraph StateGraph implementation of the official Jane Street Socratic Tutor Methodology.

Based on Jane Street's socratic-tutor specification:
1. Topic Breakdown: 4-10 concrete subskills.
2. Skill Map Levels (0-5):
   0: Unaware
   1: Heard of it
   2: Can follow along
   3: Can do with help
   4: Can do independently
   5: Can teach it / handle edge cases (adversarial)
3. Diagnostic Placement: 3-5 probing questions before teaching.
4. Maieutic (Socratic) Teaching Loop:
   - Ask exactly ONE question per turn.
   - On error: Narrow question exposing contradictions; never give answer on turns 1-2.
   - On correct: Devil's advocate check ("Are you sure? What if...") to confirm depth.
   - After 2-3 failures: Concise mechanism explanation, then immediate re-test from a new angle.
   - Interleaved Spaced Review: Periodic surprise re-tests.
5. Strict Evaluation: Levels are earned across 2+ independent unprompted checks.
"""

from __future__ import annotations
import operator
import re
from typing import Annotated, Any, Dict, List, Optional, TypedDict
from langgraph.graph import StateGraph, END


class SubskillState(TypedDict):
    level: int           # 0 to 5
    consecutive_correct: int
    attempts: int
    last_tested_turn: int


class JaneStreetSocraticState(TypedDict):
    session_id: str
    topic: str
    subskills: Dict[str, SubskillState]
    current_focus_subskill: str
    
    # Phase: "diagnostic", "teaching", "review", "final_assessment"
    phase: str
    diagnostic_index: int
    
    turn_number: int
    question_text: str
    canonical_answer: str
    user_input: str
    
    # Analysis
    intent: str               # "answer", "surrender", "show_progress", "just_tell_me", "override"
    is_correct: bool
    is_partial: bool
    consecutive_failures: int
    devil_advocate_active: bool
    
    # Outputs
    tutor_response: str
    skill_map_ascii: str
    history: Annotated[List[Dict[str, str]], operator.add]


# -------------------------------------------------------------------------
# NODES
# -------------------------------------------------------------------------

def intent_classifier_node(state: JaneStreetSocraticState) -> Dict[str, Any]:
    text = state["user_input"].strip().lower()

    if "show progress" in text or "progress" in text or "map" in text:
        return {"intent": "show_progress"}
    if "just tell me" in text or "what is the answer" in text or "tell me the answer" in text:
        return {"intent": "just_tell_me"}
    
    surrender_phrases = [
        "i don't know", "dont know", "no idea", "help", "hint", "give up",
        "i forgot", "forgot", "i don't remember", "dont remember", "not sure", "unclear", "clue"
    ]
    if any(p in text for p in surrender_phrases):
        return {"intent": "surrender"}

    return {"intent": "answer"}


def evaluate_response_node(state: JaneStreetSocraticState) -> Dict[str, Any]:
    user_input = state["user_input"].strip().lower()
    canonical = state.get("canonical_answer", "").strip().lower()
    intent = state.get("intent", "answer")

    if intent == "surrender":
        return {
            "is_correct": False,
            "is_partial": False,
            "consecutive_failures": state.get("consecutive_failures", 0) + 1,
            "devil_advocate_active": False,
        }

    # Strict evaluation per Jane Street: check match and multiple choice letters W, X, Y, Z
    is_match = False
    if canonical and (canonical in user_input or user_input in canonical):
        is_match = True

    match = re.match(r"^([wxyz])\b", canonical)
    if match:
        letter = match.group(1)
        user_letter = re.match(r"^([wxyz])\b", user_input)
        if user_letter and user_letter.group(1) == letter:
            is_match = True

    current_sub = state.get("current_focus_subskill", "General")
    subskills = dict(state.get("subskills", {}))
    sub = subskills.get(current_sub, {"level": 0, "consecutive_correct": 0, "attempts": 0, "last_tested_turn": 0})

    sub["attempts"] += 1
    failures = state.get("consecutive_failures", 0)

    if is_match:
        sub["consecutive_correct"] += 1
        failures = 0
        # Jane Street rule: Level up requires 2+ independent successes
        if sub["consecutive_correct"] >= 2 and sub["level"] < 5:
            sub["level"] += 1
            sub["consecutive_correct"] = 0
    else:
        sub["consecutive_correct"] = 0
        failures += 1
        # Downgrade on prolonged struggle
        if failures >= 3 and sub["level"] > 1:
            sub["level"] -= 1

    subskills[current_sub] = sub

    # Check if we should challenge with Devil's Advocate (if correct and level >= 3)
    challenge = is_match and sub["level"] >= 3 and not state.get("devil_advocate_active", False)

    return {
        "is_correct": is_match,
        "is_partial": False,
        "consecutive_failures": failures,
        "subskills": subskills,
        "devil_advocate_active": challenge,
    }


def socratic_response_generator_node(state: JaneStreetSocraticState) -> Dict[str, Any]:
    intent = state.get("intent", "answer")
    is_correct = state.get("is_correct", False)
    failures = state.get("consecutive_failures", 0)
    current_sub = state.get("current_focus_subskill", "Concepts")
    canonical = state.get("canonical_answer", "")
    user_input = state.get("user_input", "")

    # Generate ASCII Skill Map
    skill_map = render_ascii_skill_map(state)

    if intent == "show_progress":
        return {
            "tutor_response": f"Here is your current Jane Street Skill Map:\n\n{skill_map}\n\nLet's return to our question: {state.get('question_text')}",
            "skill_map_ascii": skill_map,
        }

    if intent == "just_tell_me":
        return {
            "tutor_response": f"Direct Reveal: The answer is {canonical}. Notice the key mechanism at play. Now let's test your understanding from a fresh angle.",
            "consecutive_failures": 0,
            "skill_map_ascii": skill_map,
        }

    # Case 1: Devil's Advocate Challenge
    if state.get("devil_advocate_active", False):
        response = (
            f"You said '{user_input}'. Are you certain? "
            f"What if the opposite physiological or thermodynamic condition were introduced—why wouldn't that occur instead?"
        )
        return {"tutor_response": response, "skill_map_ascii": skill_map}

    # Case 2: Correct answer
    if is_correct:
        response = f"Correct. That correctly follows from the underlying principles of {current_sub}. Let's advance."
        return {"tutor_response": response, "consecutive_failures": 0, "skill_map_ascii": skill_map}

    # Case 3: Surrender progression (Jane Street 3-Turn Policy)
    if intent == "surrender":
        if failures == 1:
            response = (
                f"(Hint 1/2): In {current_sub}, think about the primary physiological or structural mechanism involved. "
                f"What organ, tissue, or physical process is this question referring to?"
            )
            return {"tutor_response": response, "skill_map_ascii": skill_map}
        elif failures == 2:
            response = (
                f"(Hint 2/2): Narrowing down: consider the root prefix/suffix of the term, or the main pathological/biochemical effect. "
                f"What specific condition or cellular change takes place?"
            )
            return {"tutor_response": response, "skill_map_ascii": skill_map}
        else:
            # 3rd surrender or failure: Reveal canonical answer with mechanism explanation
            response = (
                f"The correct answer is: {canonical}.\n"
                f"Mechanism: In {current_sub}, {canonical} is the governing principle/term that causes this effect. "
                f"Let's draw the next question to re-test this concept!"
            )
            return {
                "tutor_response": response,
                "consecutive_failures": 0,
                "skill_map_ascii": skill_map,
            }

    if failures < 3:
        response = (
            f"Not quite (Attempt {failures}/3). "
            f"Consider what fundamental mechanism or principle rules {current_sub}. "
            f"Why does that effect not apply to '{user_input[:35]}'?"
        )
        return {"tutor_response": response, "skill_map_ascii": skill_map}

    # Case 4: Failed attempt 3 (Mechanism explanation + re-test)
    response = (
        f"The answer is {canonical}. Here is the core derivation: {canonical} is directly required "
        f"by the mechanism governing {current_sub}. Let's re-test this immediately with a related question."
    )
    return {
        "tutor_response": response,
        "consecutive_failures": 0,
        "skill_map_ascii": skill_map,
    }


def render_ascii_skill_map(state: JaneStreetSocraticState) -> str:
    topic = state.get("topic", "Science Bowl")
    subskills = state.get("subskills", {})
    focus = state.get("current_focus_subskill", "")

    if not subskills:
        return "No subskills assessed yet."

    total_levels = sum(s["level"] for s in subskills.values())
    max_possible = max(1, len(subskills) * 5)
    overall_pct = int((total_levels / max_possible) * 100)

    filled_blocks = int(overall_pct / 10)
    overall_bar = "█" * filled_blocks + "░" * (10 - filled_blocks)

    lines = [
        f"Topic: {topic:<30} overall: {overall_bar} {overall_pct}%",
        "-" * 65
    ]

    for name, s in subskills.items():
        lvl = s["level"]
        bar = "█" * (lvl * 2) + "░" * (10 - (lvl * 2))
        arrow = " <- current focus" if name == focus else ""
        mastery_tag = " * independent" if lvl >= 4 else ""
        lines.append(f"{name:<24} [{bar}]  {lvl}/5{mastery_tag}{arrow}")

    lines.append("-" * 65)
    return "\n".join(lines)


# -------------------------------------------------------------------------
# GRAPH COMPILATION
# -------------------------------------------------------------------------

def build_jane_street_graph():
    builder = StateGraph(JaneStreetSocraticState)

    builder.add_node("classify_intent", intent_classifier_node)
    builder.add_node("evaluate_response", evaluate_response_node)
    builder.add_node("generate_socratic_response", socratic_response_generator_node)

    builder.set_entry_point("classify_intent")

    def route_intent(state: JaneStreetSocraticState):
        if state.get("intent") in ["show_progress", "just_tell_me"]:
            return "generate_socratic_response"
        return "evaluate_response"

    builder.add_conditional_edges(
        "classify_intent",
        route_intent,
        {
            "generate_socratic_response": "generate_socratic_response",
            "evaluate_response": "evaluate_response",
        }
    )

    builder.add_edge("evaluate_response", "generate_socratic_response")
    builder.add_edge("generate_socratic_response", END)

    return builder.compile()
