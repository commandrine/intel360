# Intel360

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.2 — Stable OSINT Baseline**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor reported threats, examine historical trends and track changes in threat activity through a centralised dashboard.

## Key features

- **Ransomware intelligence:** Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence:** Track reported device infections, credential exposure and malware family trends.
- **Historical analysis:** Explore intelligence across different reporting periods.
- **Change tracking:** Identify newly discovered, amended and restored intelligence records.
- **Data provenance:** Maintain visibility of intelligence sources and retrieval status.
- **Source health monitoring:** Monitor intelligence retrieval outcomes.
- **Data export:** Export intelligence for further analysis and reporting.
- **Local-first architecture:** Retain control of collected intelligence through local database storage.
- **HTTPS support:** Secure local browser-to-application communications.
- **Database preservation:** Automatically back up existing intelligence databases before upgrades.
- **Modular architecture:** Provide a foundation for future intelligence source integrations.

## Intelligence sources

| Source | Intelligence category |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Infostealer activity and credential exposure observations |

Intel360 is an independent platform and is not affiliated with these intelligence providers.

## Technology stack

- Python
- Streamlit
- SQLite
- Pandas
- Requests
- Beautiful Soup
- mkcert (optional HTTPS implementation)

## System requirements

Intel360 is designed for Ubuntu and compatible Debian-based Linux environments.

Recommended starting configuration:

| Component | Recommendation |
|---|---|
| Operating system | Ubuntu 24.04 LTS |
| Processor | 2 virtual CPU# Intel360

**A Singapore-focused cyber threat intelligence observatory.**

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor emerging threats, examine historical trends and track changes in reported threat activity through a centralised dashboard.

### Key features

- **Ransomware intelligence** — Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence** — Track reported device infections, credential exposure and malware family trends.
- **Historical analysis** — Explore intelligence across different reporting periods.
- **Change tracking** — Identify newly discovered and amended intelligence records.
- **Data provenance** — Maintain visibility of intelligence sources and retrieval status.
- **Data export** — Export intelligence for further analysis and reporting.
- **Local-first architecture** — Retain control of collected intelligence through local database storage.
- **Modular architecture** — Support future integration of additional intelligence sources.

### Intelligence sources

- Ransomware.live
- Dark Radar

### Technology stack

- Python
- Streamlit
- SQLite

### Design philosophy

Intel360 is built around transparency, simplicity, data sovereignty and extensibility. It seeks to make publicly available cyber threat intelligence more accessible, structured and useful without requiring expensive commercial intelligence subscriptions.

### Intelligence limitations

Intel360 aggregates publicly available intelligence. Reported ransomware claims do not necessarily represent confirmed cybersecurity incidents, and infostealer observations may not represent unique victims.

The platform is intended to support cybersecurity awareness, research and intelligence analysis rather than replace independent verification or professional judgement.

### Current release

**v0.1.3.2 — Stable OSINT baseline**

Core intelligence collection, monitoring and historical analysis operate independently of AI services.
