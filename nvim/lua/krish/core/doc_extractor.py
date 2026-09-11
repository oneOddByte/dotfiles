#!/usr/bin/env python3
"""
doc_extractor.py
Extracts and converts documentation HTML from Zeal/Dash docsets to formatted Markdown for Neovim floating window preview.
"""

import sys
import os
import re
import tarfile
import urllib.parse
from html.parser import HTMLParser

class HTMLToMarkdown(HTMLParser):
    def __init__(self):
        super().__init__()
        self.output = []
        self.in_pre = False
        self.in_code = False
        self.skip_tags = {'script', 'style', 'head', 'nav', 'header', 'footer', 'svg', 'noscript'}
        self.current_skip = 0

    def handle_starttag(self, tag, attrs):
        tag = tag.lower()
        if tag in self.skip_tags:
            self.current_skip += 1
            return
        if self.current_skip > 0:
            return

        if tag in ['h1', 'h2', 'h3', 'h4', 'h5', 'h6']:
            self.output.append('\n\n### ')
        elif tag in ['p', 'div', 'dt', 'dd', 'tr', 'blockquote']:
            self.output.append('\n')
        elif tag == 'li':
            self.output.append('\n- ')
        elif tag in ['code', 'tt']:
            if not self.in_pre:
                self.output.append('`')
                self.in_code = True
        elif tag == 'pre':
            self.output.append('\n```c\n')
            self.in_pre = True
        elif tag in ['strong', 'b']:
            self.output.append('**')
        elif tag in ['em', 'i']:
            self.output.append('*')
        elif tag == 'br':
            self.output.append('\n')
        elif tag == 'td' or tag == 'th':
            self.output.append(' ')

    def handle_endtag(self, tag):
        tag = tag.lower()
        if tag in self.skip_tags:
            self.current_skip = max(0, self.current_skip - 1)
            return
        if self.current_skip > 0:
            return

        if tag in ['h1', 'h2', 'h3', 'h4', 'h5', 'h6']:
            self.output.append('\n')
        elif tag in ['code', 'tt']:
            if self.in_code and not self.in_pre:
                self.output.append('`')
                self.in_code = False
        elif tag == 'pre':
            self.output.append('\n```\n')
            self.in_pre = False
        elif tag in ['strong', 'b']:
            self.output.append('**')
        elif tag in ['em', 'i']:
            self.output.append('*')

    def handle_data(self, data):
        if self.current_skip > 0:
            return
        self.output.append(data)

    def get_markdown(self):
        raw = ''.join(self.output)
        # Normalize non-breaking spaces and zero-width spaces
        raw = raw.replace('\u00a0', ' ').replace('\u200b', '')
        lines = [line.rstrip() for line in raw.split('\n')]
        cleaned = []
        last_empty = False
        for line in lines:
            stripped = line.strip()
            if not stripped:
                if not last_empty:
                    cleaned.append('')
                    last_empty = True
            else:
                cleaned.append(line)
                last_empty = False
        return '\n'.join(cleaned).strip()

def ensure_documents_extracted(docset_path):
    """Ensure Documents directory is extracted from tarix.tgz if present."""
    resources_dir = os.path.join(docset_path, 'Contents', 'Resources')
    docs_dir = os.path.join(resources_dir, 'Documents')
    if os.path.isdir(docs_dir):
        return docs_dir

    tarix_path = os.path.join(resources_dir, 'tarix.tgz')
    if os.path.isfile(tarix_path):
        try:
            with tarfile.open(tarix_path, 'r:gz') as tar:
                # Find Documents prefix
                doc_members = []
                for m in tar.getmembers():
                    if 'Contents/Resources/Documents' in m.name:
                        # strip prefix
                        parts = m.name.split('Contents/Resources/Documents')
                        if len(parts) > 1:
                            m.name = 'Documents' + parts[1]
                            doc_members.append(m)
                if doc_members:
                    tar.extractall(path=resources_dir, members=doc_members)
                    return docs_dir
        except Exception:
            pass

    return docs_dir

def extract_doc(docset_path, rel_path):
    docs_dir = ensure_documents_extracted(docset_path)

    # Split relative path and anchor
    if '#' in rel_path:
        file_part, anchor = rel_path.split('#', 1)
    else:
        file_part, anchor = rel_path, None

    # Handle unquoting
    file_part = urllib.parse.unquote(file_part)
    html_path = os.path.join(docs_dir, file_part)

    if not os.path.exists(html_path):
        # Try finding directly under docs_dir or resources_dir
        alt_path = os.path.join(docset_path, 'Contents', 'Resources', file_part)
        if os.path.exists(alt_path):
            html_path = alt_path
        else:
            return f"# Documentation\n\nCould not find document file: `{file_part}` on disk."

    with open(html_path, 'r', encoding='utf-8', errors='ignore') as f:
        html = f.read()

    if not anchor:
        body_start = html.find('<body')
        if body_start != -1:
            html = html[body_start:]
        parser = HTMLToMarkdown()
        parser.feed(html)
        return parser.get_markdown()

    anchor = urllib.parse.unquote(anchor)
    patterns = [
        re.escape(anchor),
        re.escape(anchor.lstrip('#')),
    ]

    idx = -1
    for p in patterns:
        m = re.search(r'(?:id|name)=[\'\"]' + p + r'[\'\"]', html)
        if m:
            idx = m.start()
            break

    if idx == -1:
        idx = html.find(anchor.lstrip('#'))

    if idx == -1:
        body_start = html.find('<body')
        if body_start != -1:
            html = html[body_start:]
        parser = HTMLToMarkdown()
        parser.feed(html)
        return parser.get_markdown()

    # Look for section boundary (<dt, <tr, <div, <section)
    dt_match = html.rfind('<dt', max(0, idx - 400), idx + 50)
    if dt_match != -1:
        snippet_start = dt_match
    else:
        tr_match = html.rfind('<tr', max(0, idx - 400), idx + 50)
        if tr_match != -1:
            snippet_start = tr_match
        else:
            div_match = html.rfind('<div', max(0, idx - 400), idx + 50)
            snippet_start = div_match if div_match != -1 else idx

    snippet = html[snippet_start:snippet_start + 8000]

    # Find where section ends
    if '<dt' in snippet[:100]:
        next_dt = snippet.find('<dt class="description"', 50)
        if next_dt == -1:
            next_dt = snippet.find('<dt class=\'description\'', 50)
        if next_dt != -1:
            snippet = snippet[:next_dt]
    elif '<tr' in snippet[:100]:
        next_tr = snippet.find('<tr id=', 50)
        if next_tr == -1:
            next_tr = snippet.find('<tr id=\'', 50)
        if next_tr != -1:
            snippet = snippet[:next_tr]

    parser = HTMLToMarkdown()
    parser.feed(snippet)
    md = parser.get_markdown()
    return md if md else "No documentation content available."

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: doc_extractor.py <docset_path> <rel_path>")
        sys.exit(1)

    docset_path = sys.argv[1]
    rel_path = sys.argv[2]
    print(extract_doc(docset_path, rel_path))
