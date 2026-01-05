#!/usr/bin/env python3
"""
Chief of Staff - Reads your notes and tells you what to focus on.

This script scans:
- Daily notes for recent context
- Client folders for todos and deadlines
- Projects for status
- Invoices for unpaid items

Then synthesizes a priority list for today.
"""

import os
import json
from datetime import datetime, timedelta
from pathlib import Path
from collections import defaultdict

BASE_DIR = Path(__file__).parent.parent.parent

def get_recent_daily_notes(days=7):
    """Get daily notes from the last N days."""
    notes_dir = BASE_DIR / "notes" / "daily"
    notes = []

    if not notes_dir.exists():
        return notes

    today = datetime.now()
    for i in range(days):
        date = today - timedelta(days=i)
        filename = f"{date.strftime('%Y-%m-%d')}.md"
        filepath = notes_dir / filename
        if filepath.exists():
            with open(filepath, 'r') as f:
                notes.append({
                    'date': date.strftime('%Y-%m-%d'),
                    'content': f.read()
                })
    return notes

def get_client_todos():
    """Scan all client folders for todos."""
    clients_dir = BASE_DIR / "clients"
    todos = defaultdict(list)

    if not clients_dir.exists():
        return todos

    for client_dir in clients_dir.iterdir():
        if client_dir.is_dir():
            todos_file = client_dir / "todos.md"
            if todos_file.exists():
                with open(todos_file, 'r') as f:
                    content = f.read()
                    # Parse markdown todos (lines starting with - [ ])
                    for line in content.split('\n'):
                        line = line.strip()
                        if line.startswith('- [ ]'):
                            todos[client_dir.name].append(line[5:].strip())
    return todos

def get_unpaid_invoices():
    """Find unpaid invoices."""
    invoices_dir = BASE_DIR / "invoices"
    unpaid = []

    if not invoices_dir.exists():
        return unpaid

    for invoice_file in invoices_dir.glob("*.json"):
        with open(invoice_file, 'r') as f:
            invoice = json.load(f)
            if invoice.get('status') == 'unpaid':
                unpaid.append(invoice)
    return unpaid

def get_project_status():
    """Get status of all projects."""
    projects_dir = BASE_DIR / "projects"
    projects = []

    if not projects_dir.exists():
        return projects

    for project_dir in projects_dir.iterdir():
        if project_dir.is_dir():
            readme = project_dir / "README.md"
            status = "unknown"
            if readme.exists():
                with open(readme, 'r') as f:
                    content = f.read()
                    if 'status:' in content.lower():
                        for line in content.split('\n'):
                            if 'status:' in line.lower():
                                status = line.split(':', 1)[1].strip()
                                break
            projects.append({
                'name': project_dir.name,
                'status': status
            })
    return projects

def get_writing_in_progress():
    """Get drafts that need attention."""
    drafts_dir = BASE_DIR / "writing" / "drafts"
    drafts = []

    if not drafts_dir.exists():
        return drafts

    for draft_file in drafts_dir.glob("*.md"):
        stat = draft_file.stat()
        drafts.append({
            'name': draft_file.stem,
            'modified': datetime.fromtimestamp(stat.st_mtime).strftime('%Y-%m-%d'),
            'size': stat.st_size
        })
    return sorted(drafts, key=lambda x: x['modified'], reverse=True)

def generate_focus_report():
    """Generate the daily focus report."""
    report = []
    report.append("# Chief of Staff Report")
    report.append(f"**Date:** {datetime.now().strftime('%Y-%m-%d %H:%M')}\n")

    # Unpaid invoices (money first!)
    unpaid = get_unpaid_invoices()
    if unpaid:
        total = sum(i.get('amount', 0) for i in unpaid)
        report.append("## Outstanding Invoices")
        report.append(f"**Total outstanding:** ${total:,.2f}\n")
        for inv in unpaid:
            report.append(f"- {inv.get('client')}: ${inv.get('amount', 0):,.2f} (sent {inv.get('date', 'unknown')})")
        report.append("")

    # Client todos
    client_todos = get_client_todos()
    if client_todos:
        report.append("## Client Tasks")
        for client, todos in client_todos.items():
            report.append(f"\n### {client}")
            for todo in todos[:5]:  # Top 5 per client
                report.append(f"- [ ] {todo}")
        report.append("")

    # Writing in progress
    drafts = get_writing_in_progress()
    if drafts:
        report.append("## Writing in Progress")
        for draft in drafts[:5]:
            report.append(f"- **{draft['name']}** (last edited: {draft['modified']})")
        report.append("")

    # Projects
    projects = get_project_status()
    if projects:
        report.append("## Projects")
        for project in projects:
            report.append(f"- **{project['name']}**: {project['status']}")
        report.append("")

    # Recent notes summary
    notes = get_recent_daily_notes(3)
    if notes:
        report.append("## Recent Notes (last 3 days)")
        for note in notes:
            preview = note['content'][:200].replace('\n', ' ')
            report.append(f"\n**{note['date']}:** {preview}...")
        report.append("")

    return '\n'.join(report)

if __name__ == "__main__":
    print(generate_focus_report())
