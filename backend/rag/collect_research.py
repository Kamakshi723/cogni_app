import json
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

RAG_DIR = Path(__file__).resolve().parent
OUTPUT = RAG_DIR / "research_papers.json"

BASE = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/"

# Foundational queries + Recent (2023-2026) targeted topics for panel-grade coverage
TOPICS = {
    "stroop_2024": '("Stroop"[Title/Abstract] AND "cognitive control"[Title/Abstract]) AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "go_nogo_inhibition": '("Go/No-Go"[Title/Abstract] OR "response inhibition"[Title/Abstract]) AND "reaction time"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "working_memory_nback": '("working memory"[Title/Abstract] AND ("N-back"[Title/Abstract] OR "visuospatial"[Title/Abstract])) AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "multi_object_tracking": '("multiple object tracking"[Title/Abstract] OR "spatial attention"[Title/Abstract]) AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "task_switching": '("task switching"[Title/Abstract] OR "cognitive flexibility"[Title/Abstract]) AND "executive function"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "adaptive_cognitive_ml": '("adaptive difficulty"[Title/Abstract] OR "machine learning"[Title/Abstract]) AND "cognitive training"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "digital_biomarkers_mci": '("digital biomarkers"[Title/Abstract] OR "mobile cognitive"[Title/Abstract]) AND ("mild cognitive impairment"[Title/Abstract] OR "cognitive decline"[Title/Abstract]) AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "speed_accuracy_nonlinear": '("speed-accuracy"[Title/Abstract] OR "learning curve"[Title/Abstract]) AND "reaction time"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "neuroplasticity_transfer": '"computerized cognitive training"[Title/Abstract] AND ("neuroplasticity"[Title/Abstract] OR "far transfer"[Title/Abstract]) AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "adhd_executive": '"attention deficit"[Title/Abstract] AND "executive function"[Title/Abstract] AND "cognitive training"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "eeg_fnirs_cognition": '("EEG"[Title/Abstract] OR "fNIRS"[Title/Abstract]) AND "cognitive load"[Title/Abstract] AND ("2024/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "sleep_stress_fatigue": '("mental fatigue"[Title/Abstract] OR "sleep deprivation"[Title/Abstract]) AND "psychomotor vigilance"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "rag_healthcare_ai": '("retrieval-augmented generation"[Title/Abstract] OR "large language model"[Title/Abstract]) AND ("clinical"[Title/Abstract] OR "healthcare"[Title/Abstract]) AND ("2024/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "gamification_rehab": '("gamification"[Title/Abstract] OR "serious games"[Title/Abstract]) AND "cognitive rehabilitation"[Title/Abstract] AND ("2024/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "aging_dementia": '("cognitive reserve"[Title/Abstract] OR "older adults"[Title/Abstract]) AND "cognitive training"[Title/Abstract] AND ("2024/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
    "item_response_psychometrics": '("item response theory"[Title/Abstract] OR "computerized adaptive testing"[Title/Abstract]) AND "cognitive"[Title/Abstract] AND ("2023/01/01"[Date - Publication] : "2026/12/31"[Date - Publication])',
}

PAPERS_PER_TOPIC = 15


def request(endpoint, params):
    url = BASE + endpoint + "?" + urlencode(params)

    for attempt in range(3):
        try:
            with urlopen(url, timeout=30) as response:
                result = response.read()

            time.sleep(0.38)
            return result

        except Exception as error:
            if attempt == 2:
                raise error
            time.sleep(2 * (attempt + 1))


def search_papers(query):
    data = json.loads(
        request(
            "esearch.fcgi",
            {
                "db": "pubmed",
                "term": query,
                "retmode": "json",
                "retmax": PAPERS_PER_TOPIC,
                "sort": "relevance",
            },
        )
    )

    return data["esearchresult"]["idlist"]


def fetch_papers(ids):
    if not ids:
        return []

    xml_data = request(
        "efetch.fcgi",
        {
            "db": "pubmed",
            "id": ",".join(ids),
            "retmode": "xml",
        },
    )

    root = ET.fromstring(xml_data)
    papers = []

    for article in root.findall("./PubmedArticle"):
        pmid = article.findtext("./MedlineCitation/PMID")
        article_data = article.find("./MedlineCitation/Article")
        if article_data is None:
            continue

        title_element = article_data.find("ArticleTitle")
        title = (
            "".join(title_element.itertext()).strip()
            if title_element is not None
            else ""
        )

        abstract_sections = []
        for section in article_data.findall("./Abstract/AbstractText"):
            content = "".join(section.itertext()).strip()
            label = section.get("Label")
            if content:
                abstract_sections.append(
                    f"{label}: {content}" if label else content
                )

        abstract = "\n".join(abstract_sections)
        if not abstract:
            continue

        authors = []
        for author in article_data.findall("./AuthorList/Author"):
            last = author.findtext("LastName", "")
            first = author.findtext("ForeName", "")
            name = f"{first} {last}".strip()
            if name:
                authors.append(name)

        year = article_data.findtext("./Journal/JournalIssue/PubDate/Year")
        if not year:
            year = article_data.findtext(
                "./Journal/JournalIssue/PubDate/MedlineDate", "Unknown"
            )

        doi = None
        for identifier in article.findall("./PubmedData/ArticleIdList/ArticleId"):
            if identifier.get("IdType") == "doi":
                doi = identifier.text
                break

        papers.append(
            {
                "pmid": pmid,
                "title": title,
                "abstract": abstract,
                "authors": authors,
                "year": year,
                "doi": doi,
                "source_url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/",
            }
        )

    return papers


def main():
    collected = {}

    # Preserve existing curated corpus and merge new 2023-2026 articles
    if OUTPUT.exists():
        try:
            with open(OUTPUT, "r", encoding="utf-8") as existing_file:
                for item in json.load(existing_file):
                    pmid = item.get("pmid")
                    if pmid:
                        item.setdefault("topics", [])
                        collected[pmid] = item
            print(f"Loaded {len(collected)} existing papers from {OUTPUT.name}")
        except Exception as exc:
            print(f"Warning loading existing papers: {exc}")

    for topic, query in TOPICS.items():
        print(f"\nSearching PubMed (2023-2026): {topic}")
        try:
            ids = search_papers(query)
            papers = fetch_papers(ids)

            new_count = 0
            for paper in papers:
                pmid = paper["pmid"]
                if pmid not in collected:
                    paper["topics"] = [topic]
                    collected[pmid] = paper
                    new_count += 1
                elif topic not in collected[pmid].get("topics", []):
                    collected[pmid].setdefault("topics", []).append(topic)

            print(f"Retrieved {len(papers)} abstracts ({new_count} new)")
        except Exception as error:
            print(f"Error for {topic}: {error}")

    with open(OUTPUT, "w", encoding="utf-8") as file:
        json.dump(list(collected.values()), file, indent=2, ensure_ascii=False)

    print("\nResearch collection complete!")
    print("Total unique papers:", len(collected))
    print("Saved to:", OUTPUT)


if __name__ == "__main__":
    main()
