#!/usr/bin/env python3
"""
Blog Publishing - Publish from your writing folder.

Moves drafts to published with proper frontmatter and metadata.
Can output to various formats (markdown, HTML, JSON for APIs).
"""

import os
import json
import shutil
from datetime import datetime
from pathlib import Path
import re

BASE_DIR = Path(__file__).parent.parent.parent

def list_drafts():
    """List all drafts available for publishing."""
    drafts_dir = BASE_DIR / "writing" / "drafts"
    drafts = []

    if not drafts_dir.exists():
        return drafts

    for draft in drafts_dir.glob("*.md"):
        stat = draft.stat()
        with open(draft, 'r') as f:
            content = f.read()
            # Try to extract title from first heading
            title = draft.stem
            for line in content.split('\n'):
                if line.startswith('# '):
                    title = line[2:].strip()
                    break

        drafts.append({
            'filename': draft.name,
            'title': title,
            'modified': datetime.fromtimestamp(stat.st_mtime).strftime('%Y-%m-%d'),
            'words': len(content.split())
        })

    return sorted(drafts, key=lambda x: x['modified'], reverse=True)

def publish_draft(draft_name, slug=None, tags=None):
    """
    Publish a draft to the published folder.

    Args:
        draft_name: Name of the draft file (with or without .md)
        slug: URL-friendly slug (auto-generated if not provided)
        tags: List of tags for the post
    """
    if not draft_name.endswith('.md'):
        draft_name += '.md'

    draft_path = BASE_DIR / "writing" / "drafts" / draft_name
    if not draft_path.exists():
        return {'success': False, 'error': f'Draft not found: {draft_name}'}

    with open(draft_path, 'r') as f:
        content = f.read()

    # Extract or generate metadata
    title = draft_name.replace('.md', '').replace('-', ' ').title()
    for line in content.split('\n'):
        if line.startswith('# '):
            title = line[2:].strip()
            break

    if not slug:
        slug = re.sub(r'[^a-z0-9]+', '-', title.lower()).strip('-')

    # Create frontmatter
    frontmatter = f"""---
title: "{title}"
date: {datetime.now().strftime('%Y-%m-%d')}
slug: {slug}
tags: {json.dumps(tags or [])}
status: published
---

"""

    # Check if content already has frontmatter
    if content.startswith('---'):
        # Replace existing frontmatter
        parts = content.split('---', 2)
        if len(parts) >= 3:
            content = parts[2].strip()

    published_content = frontmatter + content

    # Save to published folder
    published_dir = BASE_DIR / "writing" / "published"
    published_dir.mkdir(parents=True, exist_ok=True)

    published_path = published_dir / f"{slug}.md"
    with open(published_path, 'w') as f:
        f.write(published_content)

    # Optionally remove from drafts (or archive)
    archive_dir = BASE_DIR / "writing" / "drafts" / ".archived"
    archive_dir.mkdir(parents=True, exist_ok=True)
    shutil.move(str(draft_path), str(archive_dir / draft_name))

    return {
        'success': True,
        'title': title,
        'slug': slug,
        'path': str(published_path),
        'words': len(content.split())
    }

def list_published():
    """List all published posts."""
    published_dir = BASE_DIR / "writing" / "published"
    posts = []

    if not published_dir.exists():
        return posts

    for post in published_dir.glob("*.md"):
        with open(post, 'r') as f:
            content = f.read()

        # Parse frontmatter
        metadata = {}
        if content.startswith('---'):
            parts = content.split('---', 2)
            if len(parts) >= 3:
                for line in parts[1].strip().split('\n'):
                    if ':' in line:
                        key, value = line.split(':', 1)
                        metadata[key.strip()] = value.strip().strip('"')

        posts.append({
            'filename': post.name,
            'title': metadata.get('title', post.stem),
            'date': metadata.get('date', 'unknown'),
            'slug': metadata.get('slug', post.stem),
            'tags': metadata.get('tags', '[]')
        })

    return sorted(posts, key=lambda x: x['date'], reverse=True)

def generate_blog_index():
    """Generate a blog index/feed as JSON."""
    posts = list_published()
    return json.dumps({
        'posts': posts,
        'generated': datetime.now().isoformat(),
        'count': len(posts)
    }, indent=2)

if __name__ == "__main__":
    import sys

    if len(sys.argv) < 2:
        print("Usage:")
        print("  blog.py list          - List drafts")
        print("  blog.py published     - List published posts")
        print("  blog.py publish NAME  - Publish a draft")
        print("  blog.py feed          - Generate JSON feed")
        sys.exit(1)

    cmd = sys.argv[1]

    if cmd == "list":
        drafts = list_drafts()
        print(f"Found {len(drafts)} drafts:\n")
        for d in drafts:
            print(f"  - {d['title']} ({d['words']} words, {d['modified']})")

    elif cmd == "published":
        posts = list_published()
        print(f"Found {len(posts)} published posts:\n")
        for p in posts:
            print(f"  - {p['title']} ({p['date']})")

    elif cmd == "publish":
        if len(sys.argv) < 3:
            print("Please specify draft name")
            sys.exit(1)
        result = publish_draft(sys.argv[2])
        if result['success']:
            print(f"Published: {result['title']}")
            print(f"  Slug: {result['slug']}")
            print(f"  Path: {result['path']}")
        else:
            print(f"Error: {result['error']}")

    elif cmd == "feed":
        print(generate_blog_index())
