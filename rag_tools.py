"""
RAG Tools for integrating Azure AI Search with the Realtime Assistant.

This module provides tools for searching a knowledge base and reporting grounding sources.
Adapted for use with Chainlit and RealtimeClient architecture.
"""

import os
import re
from typing import Any, Dict
from chainlit.logger import logger
from azure.core.credentials import AzureKeyCredential
from azure.identity import DefaultAzureCredential
from azure.search.documents import SearchClient
from azure.search.documents.models import VectorizableTextQuery


# Pattern to validate source identifiers
KEY_PATTERN = re.compile(r'^[a-zA-Z0-9_=\-]+$')


def create_search_client() -> SearchClient:
    """
    Create and return an Azure Search client using configuration from environment variables.
    
    Returns:
        SearchClient: Configured Azure Search client
    """
    search_endpoint = os.environ.get("AZURE_SEARCH_ENDPOINT")
    search_index = os.environ.get("AZURE_SEARCH_INDEX")
    search_key = os.environ.get("AZURE_SEARCH_API_KEY")
    
    if not search_endpoint or not search_index:
        raise ValueError("Missing required Azure Search configuration in environment variables")
    
    # Use API key if available, otherwise use DefaultAzureCredential
    credentials = AzureKeyCredential(search_key) if search_key else DefaultAzureCredential()
    
    return SearchClient(
        endpoint=search_endpoint,
        index_name=search_index,
        credential=credentials
    )


async def search_knowledge_base(query: str) -> str:
    """
    Search the hypertension knowledge base using Azure AI Search.
    
    Args:
        query: The search query string
        
    Returns:
        str: Formatted search results with sources
    """
    try:
        logger.info(f"\n{'='*80}")
        logger.info(f"SEARCH QUERY: '{query}'")
        logger.info(f"{'='*80}\n")
        
        # Get configuration from environment
        semantic_configuration = os.environ.get("AZURE_SEARCH_SEMANTIC_CONFIGURATION")
        identifier_field = os.environ.get("AZURE_SEARCH_IDENTIFIER_FIELD", "content_id")
        content_field = os.environ.get("AZURE_SEARCH_CONTENT_FIELD", "content_text")
        embedding_field = os.environ.get("AZURE_SEARCH_EMBEDDING_FIELD", "content_embedding")
        use_vector_query = os.getenv("AZURE_SEARCH_USE_VECTOR_QUERY", "true").lower() == "true"
        
        # Create search client
        search_client = create_search_client()
        
        # Prepare vector query if enabled
        vector_queries = []
        if use_vector_query:
            vector_queries.append(
                VectorizableTextQuery(
                    text=query,
                    k_nearest_neighbors=50,
                    fields=embedding_field
                )
            )
        
        # Perform hybrid search with semantic ranking
        search_results = search_client.search(
            search_text=query,
            query_type="semantic" if semantic_configuration else "simple",
            semantic_configuration_name=semantic_configuration,
            top=5,
            vector_queries=vector_queries,
            select=[identifier_field, content_field]
        )
        
        # Format results
        result = ""
        result_count = 0
        
        for r in search_results:
            result_count += 1
            source_id = r[identifier_field]
            content = r[content_field]
            
            logger.info(f"SEARCH RESULT #{result_count}:")
            logger.info(f"  Source: {source_id}")
            logger.info(f"  Content Preview: {content[:200]}..." if len(content) > 200 else f"  Content: {content}")
            logger.info(f"{'-'*80}\n")
            
            result += f"[{source_id}]: {content}\n-----\n"
        
        logger.info(f"Total search results found: {result_count}\n")
        
        if result_count == 0:
            return "No relevant information found in the knowledge base for this query."
        
        search_client.close()
        return result
        
    except Exception as e:
        logger.error(f"Error searching knowledge base: {str(e)}")
        return f"Error searching knowledge base: {str(e)}"


async def get_grounding_sources(source_ids: list[str]) -> Dict[str, Any]:
    """
    Retrieve detailed information about grounding sources.
    
    Args:
        source_ids: List of source identifiers to retrieve
        
    Returns:
        Dict containing detailed source information
    """
    try:
        # Validate source IDs
        valid_sources = [s for s in source_ids if KEY_PATTERN.match(s)]
        
        if not valid_sources:
            logger.warning("No valid source IDs provided for grounding")
            return {"sources": []}
        
        logger.info(f"\n{'='*80}")
        logger.info(f"GROUNDING REPORT")
        logger.info(f"Number of sources: {len(valid_sources)}")
        logger.info(f"Source IDs: {', '.join(valid_sources)}")
        logger.info(f"{'='*80}\n")
        
        # Get configuration
        identifier_field = os.environ.get("AZURE_SEARCH_IDENTIFIER_FIELD", "content_id")
        title_field = os.environ.get("AZURE_SEARCH_TITLE_FIELD", "document_title")
        content_field = os.environ.get("AZURE_SEARCH_CONTENT_FIELD", "content_text")
        
        # Create search client
        search_client = create_search_client()
        
        # Search for the specific sources
        list_query = " OR ".join(valid_sources)
        search_results = search_client.search(
            search_text=list_query,
            search_fields=[identifier_field],
            select=[identifier_field, title_field, content_field],
            top=len(valid_sources),
            query_type="full"
        )
        
        # Collect grounding information
        docs = []
        grounding_count = 0
        
        for r in search_results:
            grounding_count += 1
            content_id = r[identifier_field]
            title = r.get(title_field, "Unknown")
            content_text = r[content_field]
            
            logger.info(f"GROUNDED SOURCE #{grounding_count}:")
            logger.info(f"  Content ID: {content_id}")
            logger.info(f"  Title: {title}")
            logger.info(f"  Content Preview: {content_text[:200]}..." if len(content_text) > 200 else f"  Content: {content_text}")
            logger.info(f"{'-'*80}\n")
            
            docs.append({
                "content_id": content_id,
                "title": title,
                "content": content_text
            })
        
        logger.info(f"Total grounded sources processed: {grounding_count}\n")
        
        search_client.close()
        return {"sources": docs}
        
    except Exception as e:
        logger.error(f"Error retrieving grounding sources: {str(e)}")
        return {"sources": [], "error": str(e)}


# Tool definitions for the assistant
def get_rag_tools():
    """
    Get the RAG tool definitions for the assistant.
    
    Returns:
        List of tool definitions
    """
    return [
        {
            "name": "search_hypertension_knowledge",
            "description": "Search the hypertension knowledge base for medical information, treatment guidelines, patient education materials, and remote patient monitoring details. The knowledge base contains comprehensive information about hypertension management. Always use this tool before answering medical or hypertension-related questions.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "Search query for the knowledge base. Use clear, specific medical terminology."
                    }
                },
                "required": ["query"],
            },
            "returns": lambda params: search_knowledge_base(params["query"]),
        },
        {
            "name": "report_grounding",
            "description": "Report and cite sources from the knowledge base that were used to answer a question. Always use this tool after providing information from the knowledge base to maintain transparency and credibility. Sources appear in square brackets before each knowledge base passage.",
            "parameters": {
                "type": "object",
                "properties": {
                    "sources": {
                        "type": "array",
                        "items": {
                            "type": "string"
                        },
                        "description": "List of source identifiers (from square brackets) that were actually used to formulate the response. Only include sources that directly contributed to the answer."
                    }
                },
                "required": ["sources"],
            },
            "returns": lambda params: get_grounding_sources(params["sources"]),
        }
    ]
