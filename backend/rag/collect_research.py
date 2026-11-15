
import json
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

RAG_DIR = Path(__file__).resolve().parent
OUTPUT = RAG_DIR / "research_papers.json"

BASE = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/"

TOPICS = {
    "stroop": "Stroop effect cognitive control",
    "selective_attention": "selective attention cognitive psychology",
    "sustained_attention": "sustained attention vigilance",
    "working_memory": "working memory cognitive performance",
    "visual_memory": "visual memory recognition recall",
    "sequence_recall": "serial order memory sequence recall",
    "reaction_time": "reaction time cognitive processing speed",
    "cognitive_training": "cognitive training practice effects transfer"
}

PAPERS_PER_TOPIC = 10


def request(endpoint, params):
    url = BASE + endpoint + "?" + urlencode(params)

    for attempt in range(3):
        try:
            with urlopen(url, timeout=30) as response:
                result = response.read()

            time.sleep(0.4)
            return result

        except Exception as error:
            if attempt == 2:
                raise error
            time.sleep(2 * (attempt + 1))


def search_papers(query):
    data = json.loads(request("esearch.fcgi", {
        "db": "pubmed",
        "term": query,
        "retmode": "json",
        "retmax": PAPERS_PER_TOPIC,
        "sort": "relevance"
    }))

    return data["esearchresult"]["idlist"]


def fetch_papers(ids):
    if not ids:
        return []

    xml_data = request("efetch.fcgi", {
        "db": "pubmed",
        "id": ",".join(ids),
        "retmode": "xml"
    })

    root = ET.fromstring(xml_data)
    papers = []

    for article in root.findall("./PubmedArticle"):
        pmid = article.findtext("./MedlineCitation/PMID")

        article_data = article.find(
            "./MedlineCitation/Article"
        )

        if article_data is None:
            continue

        title_element = article_data.find("ArticleTitle")
        title = (
            "".join(title_element.itertext()).strip()
            if title_element is not None
            else ""
        )

        abstract_sections = []
        for section in article_data.findall(
            "./Abstract/AbstractText"
        ):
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
        for author in article_data.findall(
            "./AuthorList/Author"
        ):
            last = author.findtext("LastName", "")
            first = author.findtext("ForeName", "")
            name = f"{first} {last}".strip()

            if name:
                authors.append(name)

        year = article_data.findtext(
            "./Journal/JournalIssue/PubDate/Year"
        )

        if not year:
            year = article_data.findtext(
                "./Journal/JournalIssue/PubDate/MedlineDate",
                "Unknown"
            )

        doi = None
        for identifier in article.findall(
            "./PubmedData/ArticleIdList/ArticleId"
        ):
            if identifier.get("IdType") == "doi":
                doi = identifier.text
                break

        papers.append({
            "pmid": pmid,
            "title": title,
            "abstract": abstract,
            "authors": authors,
            "year": year,
            "doi": doi,
            "source_url": (
                f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/"
            )
        })

    return papers


def main():
    collected = {}

    for topic, query in TOPICS.items():
        print(f"\nSearching: {topic}")

        try:
            ids = search_papers(query)
            papers = fetch_papers(ids)

            for paper in papers:
                pmid = paper["pmid"]

                if pmid not in collected:
                    paper["topics"] = [topic]
                    collected[pmid] = paper
                elif topic not in collected[pmid]["topics"]:
                    collected[pmid]["topics"].append(topic)

            print(f"Retrieved {len(papers)} papers with abstracts")

        except Exception as error:
            print(f"Error for {topic}: {error}")

    with open(OUTPUT, "w", encoding="utf-8") as file:
        json.dump(
            list(collected.values()),
            file,
            indent=2,
            ensure_ascii=False
        )

    print("\nResearch collection complete!")
    print("Unique papers:", len(collected))
    print("Saved to:", OUTPUT)


if __name__ == "__main__":
    main()
