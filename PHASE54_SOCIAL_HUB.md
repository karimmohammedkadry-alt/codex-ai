# Phase 54 — Social Hub Expansion

## Social Hub tabs
- Accounts
- Content Planner
- Campaigns
- Analytics

## Content Planner
- Plan posts by platform and optional account/campaign.
- Content formats: Reel, Post, Story, Carousel, Live, Short, Video.
- Track idea, draft, approved, scheduled, published, and cancelled states.
- Scheduled posts require a date/time.
- Published posts can store the public post URL.
- Platform selection filters the account and campaign pickers to matching platform records.

## Campaigns
- Track platform, objective, budget, currency, start/end dates, audience, notes, and status.
- Add daily spend, impressions, reach, clicks, leads, conversions, and attributed revenue.
- Daily metrics upsert by campaign/date to prevent duplicate daily rows.
- Campaign dashboard calculates spend, CPL, and ROAS using the campaign's own currency.

## Analytics
- Compare platform accounts using the latest recorded account metrics.
- Calculate engagement rate as engagements divided by reach.
- Show follower change between the latest two measurements.
- Aggregate campaign spend/revenue/ROAS by currency without combining different currencies.

## Access and audit
- Existing `social.view` and `social.manage` permissions govern all pages and writes.
- New campaigns, content plans, and campaign metric records have RLS.
- New tables have audit-log triggers.
- No OAuth tokens or passwords are stored.

## Limitations
- Account metrics remain manual; platform API synchronization is not enabled.
- No automatic publishing or ad buying is performed.
- OAuth needs platform developer app credentials, redirect configuration, and approved permissions; none were supplied or invented.
- Campaign attributed revenue is manually recorded and should not be mistaken for verified accounting revenue.
- No social accounts, campaigns, posts, or metrics were seeded.
