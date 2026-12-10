# Phase 57 — Finance Currency Consistency

## Problem found
The operational finance UI stored currency on records but forced new payments, expenses, project financials, and subscriptions to EGP. Its summary also silently excluded non-EGP records while labeling the results as general totals. Project financials were displayed as EGP even when the row stored another currency.

## Changes
- Added explicit EGP, USD, and SAR selection to payment, expense, project-financial, and subscription forms.
- New records now persist the selected currency instead of silently forcing EGP.
- Finance summaries group paid receipts, pending payments, expenses, and net cash movement by currency. Different currencies are never added together.
- Project contract and actual-cost values display using the currency stored on that project-financial record.
- Summary labels now state that the current dashboard aggregates only the latest 50 loaded payments and latest 50 loaded expenses; it is not a complete accounting balance.
- No database migration was required; the existing currency columns are text and the inspected constraints do not restrict currency values.

## Scope and limitations
- This phase does not add exchange-rate conversion or combine currencies into a base-currency total.
- It does not implement double-entry accounting or treat cash movement as accounting profit.
- Existing records with a null/unknown currency display as EGP by the existing schema default.
- No business records, users, or permissions were modified.
- No automated tests, Flutter builds, or APK builds were run, per the requested workflow.
