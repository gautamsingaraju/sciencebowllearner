"""
Pipeline for extracting, cleaning, and structuring DOE NSB Anki package.
Follows Repository and ETL design patterns.
"""

from __future__ import annotations
import collections
import dataclasses
import html
import json
import logging
import re
import sqlite3
import zipfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger("CorpusIngestion")


@dataclasses.dataclass
class NSBQuestion:
    id: int
    front: str
    back: str
    meta: str
    concepts: str
    source_url: str
    discipline: str
    subtopic: str
    learning_area: str
    format: str  # Multiple_Choice | Short_Answer
    type: str    # Toss_Up | Bonus
    tier: str    # Rd_1-5 | Rd_6-10 | Rd_11-15 | National_Finals | Unknown
    roi: str     # High | Medium | Standard
    choices: Dict[str, str] = dataclasses.field(default_factory=dict)
    stem: str = ""

    def to_dict(self) -> dict:
        return dataclasses.asdict(self)


class NSBParser:
    """Extracts, cleans, and structures raw question strings."""

    @staticmethod
    def clean_text(raw_text: str) -> str:
        if not raw_text:
            return ""
        # Decode HTML entities
        text = html.unescape(raw_text)
        # Normalize breaks
        text = re.sub(r"<br\s*/?>", "\n", text, flags=re.IGNORECASE)
        # Strip remaining tags
        text = re.sub(r"<[^>]+>", "", text)
        return text.strip()

    @staticmethod
    def parse_multiple_choice(front_text: str) -> Tuple[str, Dict[str, str]]:
        """Parses multiple choice options (W, X, Y, Z) if present."""
        cleaned = NSBParser.clean_text(front_text)
        
        # Regex to locate W) ... X) ... Y) ... Z) ...
        # Match standard NSB choices
        pattern = r"(?:^|\n)\s*([WXYZ])\)\s*(.*?)(?=(?:\n\s*[WXYZ]\)|$))"
        matches = list(re.finditer(pattern, cleaned, flags=re.DOTALL))
        
        if len(matches) == 4:
            stem = cleaned[:matches[0].start()].strip()
            choices = {m.group(1): m.group(2).strip() for m in matches}
            return stem, choices
        
        return cleaned, {}


class AnkiCorpusExtractor:
    """Extracts questions and builds structured taxonomy from .apkg file."""

    def __init__(self, apkg_path: Path):
        self.apkg_path = apkg_path

    def extract(self) -> List[NSBQuestion]:
        if not self.apkg_path.exists():
            raise FileNotFoundError(f"Corpus file not found: {self.apkg_path}")

        logger.info(f"Unpacking Anki corpus: {self.apkg_path}")
        with zipfile.ZipFile(self.apkg_path) as z:
            with z.open("collection.anki2") as f:
                db_bytes = f.read()

        conn = sqlite3.connect(":memory:")
        conn.deserialize(db_bytes)
        cursor = conn.cursor()

        cursor.execute("SELECT id, flds, tags FROM notes")
        rows = cursor.fetchall()
        logger.info(f"Loaded {len(rows)} raw notes from Anki database.")

        questions: List[NSBQuestion] = []

        for row in rows:
            nid, flds_raw, tags_raw = row
            fields = flds_raw.split("\x1f")
            
            front = fields[0] if len(fields) > 0 else ""
            back = fields[1] if len(fields) > 1 else ""
            meta = fields[2] if len(fields) > 2 else ""
            concepts = fields[3] if len(fields) > 3 else ""
            source_url = fields[4] if len(fields) > 4 else ""

            # Tag extraction
            tags = tags_raw.strip().split()
            discipline = "General_Science"
            subtopic = "General"
            learning_area = concepts or "General"
            q_format = "Short_Answer"
            q_type = "Toss_Up"
            tier = "Rd_1-5"
            roi = "Standard"

            for tag in tags:
                if tag.startswith("NSB::Format::"):
                    q_format = tag.replace("NSB::Format::", "")
                elif tag.startswith("NSB::Type::"):
                    q_type = tag.replace("NSB::Type::", "")
                elif tag.startswith("NSB::Tier::"):
                    tier = tag.replace("NSB::Tier::", "")
                elif tag.startswith("NSB::ROI::"):
                    roi = tag.replace("NSB::ROI::", "")
                elif tag.startswith("NSB::") and not any(tag.startswith(x) for x in ["NSB::Set::"]):
                    parts = tag.split("::")
                    if len(parts) >= 2:
                        discipline = parts[1]
                    if len(parts) >= 3:
                        subtopic = parts[2].replace("_", " ")
                    if len(parts) >= 4:
                        learning_area = parts[3].replace("_", " ")

            stem, choices = NSBParser.parse_multiple_choice(front)

            q = NSBQuestion(
                id=nid,
                front=NSBParser.clean_text(front),
                back=NSBParser.clean_text(back),
                meta=NSBParser.clean_text(meta),
                concepts=NSBParser.clean_text(concepts),
                source_url=source_url.strip(),
                discipline=discipline.replace("_", " "),
                subtopic=subtopic,
                learning_area=learning_area,
                format=q_format,
                type=q_type,
                tier=tier,
                roi=roi,
                choices=choices,
                stem=stem or NSBParser.clean_text(front),
            )
            questions.append(q)

        conn.close()
        logger.info(f"Successfully processed {len(questions)} questions.")
        return questions


def build_taxonomy_tree(questions: List[NSBQuestion]) -> dict:
    """Builds a hierarchical tree: Discipline -> Subtopic -> Learning Area -> Question Count."""
    tree: Dict[str, Dict[str, Dict[str, int]]] = collections.defaultdict(
        lambda: collections.defaultdict(lambda: collections.defaultdict(int))
    )
    for q in questions:
        tree[q.discipline][q.subtopic][q.learning_area] += 1
    return tree


def export_dataset(questions: List[NSBQuestion], output_dir: Path):
    output_dir.mkdir(parents=True, exist_ok=True)
    
    # 1. Export JSON
    json_path = output_dir / "corpus.json"
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump([q.to_dict() for q in questions], f, indent=2)
    logger.info(f"Wrote full JSON corpus to: {json_path}")

    # 2. Export Taxonomy Index
    taxonomy = build_taxonomy_tree(questions)
    taxonomy_path = output_dir / "taxonomy.json"
    with open(taxonomy_path, "w", encoding="utf-8") as f:
        json.dump(taxonomy, f, indent=2)
    logger.info(f"Wrote taxonomy manifest to: {taxonomy_path}")

    # 3. Export fast SQLite DB with FTS5 for local searching & sampling
    sqlite_path = output_dir / "corpus.db"
    if sqlite_path.exists():
        sqlite_path.unlink()
    
    conn = sqlite3.connect(sqlite_path)
    cur = conn.cursor()
    cur.execute("""
        CREATE TABLE questions (
            id INTEGER PRIMARY KEY,
            stem TEXT,
            front TEXT,
            back TEXT,
            meta TEXT,
            concepts TEXT,
            source_url TEXT,
            discipline TEXT,
            subtopic TEXT,
            learning_area TEXT,
            format TEXT,
            type TEXT,
            tier TEXT,
            roi TEXT,
            choices_json TEXT
        )
    """)
    cur.execute("CREATE INDEX idx_discipline ON questions(discipline)")
    cur.execute("CREATE INDEX idx_subtopic ON questions(subtopic)")
    cur.execute("CREATE INDEX idx_learning_area ON questions(learning_area)")
    cur.execute("CREATE INDEX idx_tier ON questions(tier)")

    for q in questions:
        cur.execute("""
            INSERT INTO questions VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            q.id, q.stem, q.front, q.back, q.meta, q.concepts, q.source_url,
            q.discipline, q.subtopic, q.learning_area, q.format, q.type, q.tier, q.roi,
            json.dumps(q.choices)
        ))

    conn.commit()
    conn.close()
    logger.info(f"Indexed SQLite corpus with search indexes at: {sqlite_path}")


if __name__ == "__main__":
    corpus_file = Path("/Users/gsingaraju/Downloads/DOE_NSB_Full_Corpus.apkg")
    out_dir = Path("data")
    extractor = AnkiCorpusExtractor(corpus_file)
    dataset = extractor.extract()
    export_dataset(dataset, out_dir)
