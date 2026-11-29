# SPEC: Phase 01 - Corpus Ingestion & Taxonomy Normalization

## Goal
Ingest `DOE_NSB_Full_Corpus.apkg`, clean HTML entities, parse multiple choice choices (W, X, Y, Z), extract tags into a multi-tier taxonomy, and export high-performance SQLite and JSON repositories.

## Requirements
1. **Unpack Anki Archive**: Extract `collection.anki2` SQLite file in-memory.
2. **Text Normalization**: Convert HTML breaks (`<br>`) into newlines, unescape entities (`&amp;`), and strip remaining styling.
3. **Choice Parsing**: Accurately split multiple choice questions into question stem and choices dictionary `{W, X, Y, Z}`.
4. **Taxonomy Generation**: Map tags into Disciplines (Physics, Chemistry, Biology, Mathematics, Earth & Space, Energy, General Science), Subtopics, Learning Areas, Formats, Types, and Tiers.
5. **Storage Output**:
   - `data/corpus.json`: Full array of 12,018 structured objects.
   - `data/taxonomy.json`: Hierarchical tree index.
   - `data/corpus.db`: Indexed SQLite database for fast queries.
