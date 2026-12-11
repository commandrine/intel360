# Intel360 by Commandrine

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
