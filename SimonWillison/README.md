# Simon Willison's Tools & Research Repos

## Who is Simon Willison?

Simon Willison is a prolific open-source developer, co-creator of Django, and one of the most active builders in the AI/LLM tools space. He maintains **952+ GitHub repositories** under [github.com/simonw](https://github.com/simonw) and writes extensively at [simonwillison.net](https://simonwillison.net/).

---

## Major Projects

### 1. Datasette — Explore & Publish Data

**Repo:** [simonw/datasette](https://github.com/simonw/datasette) | **Site:** [datasette.io](https://datasette.io/)

Datasette is an open-source multi-tool for **exploring and publishing data**. You point it at a SQLite database and it instantly gives you:

- An interactive web UI to browse, search, and filter tables
- An automatic JSON API for every table, view, and query
- Faceted browse (click to filter by common column values)
- One-command deployment to Heroku or Google Cloud Run (packages the app + database into a Docker image)

**Target users:** data journalists, museum curators, archivists, local governments, scientists, researchers — anyone with data to share.

### 2. sqlite-utils — SQLite Swiss Army Knife

**Repo:** [simonw/sqlite-utils](https://github.com/simonw/sqlite-utils) | **Docs:** [sqlite-utils.datasette.io](https://sqlite-utils.datasette.io/)

A Python CLI utility **and** library for manipulating SQLite databases. Key capabilities:

- Pipe JSON, CSV, or TSV directly into a new SQLite database (auto-creates schema)
- Run in-memory SQL queries against CSV/TSV/JSON files
- Insert, upsert, update, and transform data from the command line
- Designed as a companion to Datasette — wrangle your data with sqlite-utils, then explore it with Datasette

### 3. LLM — Language Models on the Command Line

**Repo:** [simonw/llm](https://github.com/simonw/llm)

A CLI tool **and** Python library for interacting with dozens of LLMs (OpenAI, Anthropic Claude, Google Gemini, Meta Llama, local models via Ollama, etc.):

- **Plugin system** — extend it with plugins for remote APIs or local models
- **Tool support** (v0.26+) — grant LLMs access to Python functions they can call
- **Multi-modal** — supports images, audio, and video inputs
- **Conversation logging** — automatically logs all prompts/responses to SQLite, which you can then explore with Datasette
- **Embeddings** — calculate, store, and query vector embeddings

### 4. shot-scraper — Automated Screenshots & Web Scraping

**Repo:** [simonw/shot-scraper](https://github.com/simonw/shot-scraper)

A command-line utility for taking automated screenshots of websites using a headless browser. Also used to:

- Execute JavaScript on pages and capture output
- Extract content using Readability.js for clean text extraction
- Pipe web content into LLM workflows

### 5. files-to-prompt — Directory to LLM Prompt

**Repo:** [simonw/files-to-prompt](https://github.com/simonw/files-to-prompt)

Concatenates a directory full of files into a single prompt for use with LLMs. Essential for feeding entire codebases or project directories into an LLM context window. Built entirely using Claude 3 Opus as a demonstration project.

### 6. strip-tags — Remove HTML Tags

**Repo:** [github.com/simonw/strip-tags](https://github.com/simonw/strip-tags)

Strips HTML tags from input text. HTML tags consume a lot of tokens and are usually irrelevant to LLM prompts. For Simon's blog homepage, stripping tags **cuts token count by more than half**.

### 7. ttok — Token Counter & Truncator

Accepts text via stdin, tokenizes it, and can truncate to a specified number of tokens. Useful for staying within context limits when piping content into LLMs.

---

## The Two "Meta" Repos

### simonw/tools — Vibe-Coded HTML/JS Tools

**Repo:** [simonw/tools](https://github.com/simonw/tools) | **Site:** [tools.simonwillison.net](https://tools.simonwillison.net/)

A collection of **150+ single-file HTML/JavaScript tools**, almost entirely generated using LLMs (mostly Claude). Each tool is a standalone HTML page deployed via GitHub Pages. Examples include converters, visualizers, and interactive utilities.

Key details:
- Every tool's source is viewable on GitHub
- Commits typically include the prompt or a link to the LLM transcript used to build it
- Simon published a set of useful patterns for building these tools, making it a reference for "vibe coding"

### simonw/research — AI-Generated Research Projects

**Repo:** [simonw/research](https://github.com/simonw/research)

Each directory is a **standalone research project carried out entirely by an LLM** (usually Claude Code). Every line of text and code is LLM-generated. Projects include:

- **Blog post tagging** — training scikit-learn classifiers to auto-tag 20+ years of untagged blog posts
- **node-pyodide** — running Python (via WebAssembly/Pyodide) inside Node.js
- **python-markdown-comparison** — benchmarking 7 Python Markdown libraries
- **SQLite Query Linter** — a Python library for rule-based SQL query analysis

A GitHub Actions workflow uses GitHub Models to auto-generate a README summary for each new project.

---

## How the Tools Fit Together (The Pipeline)

Simon's tools form a composable **Unix-philosophy pipeline** for LLM-powered data work:

```
Web page → shot-scraper (extract) → strip-tags (clean) → ttok (truncate) → llm (process)
                                                                               ↓
Directory → files-to-prompt (concatenate) ─────────────────────────────→ llm (analyze)
                                                                               ↓
                                                                         SQLite log
                                                                               ↓
                                                            sqlite-utils (query/transform)
                                                                               ↓
                                                                   Datasette (explore/publish)
```

Each tool does one thing well and pipes into the next. This is what makes the ecosystem so powerful — they're designed to compose.

---

## Summary Table

| Tool | Purpose | Type |
|------|---------|------|
| **Datasette** | Explore & publish SQLite data as a web app + API | Python web app |
| **sqlite-utils** | Create, query, and transform SQLite databases | Python CLI + library |
| **LLM** | Access any LLM from the command line | Python CLI + library |
| **shot-scraper** | Automated screenshots & web scraping | Python CLI |
| **files-to-prompt** | Concatenate files into a single LLM prompt | Python CLI |
| **strip-tags** | Remove HTML tags from text | Python CLI |
| **ttok** | Count/truncate tokens | Python CLI |
| **simonw/tools** | 150+ vibe-coded HTML/JS utilities | HTML/JS (GitHub Pages) |
| **simonw/research** | AI-generated research projects | Mixed (Claude Code) |
