"""Main application file for the simple function calling demo.

This script demonstrates how to use Chainlit and a RealtimeClient to handle:
- Text-based and audio-based user input
- A simple assistant that can perform basic technical support tasks
- Real-time conversation event handling and logging

Sections:
1) Imports & Setup
2) Assistant Configuration
3) Realtime Client Setup & Event Handlers
4) Chainlit Callbacks (Chat, Audio, etc.)
"""

# =============================================================================
# 1) Imports & Setup
# =============================================================================

import chainlit as cl
from uuid import uuid4
from chainlit.logger import logger
import json
import os

from realtime2 import RealtimeClient
from dotenv import load_dotenv
from rag_tools import get_rag_tools

# Load environment variables from a .env file if present
load_dotenv(override=True)

# Load patient personas from JSON file
def load_patient_personas():
    """Load patient personas from the data/personas.json file."""
    personas_path = os.path.join(os.path.dirname(__file__), 'data', 'personas.json')
    try:
        with open(personas_path, 'r') as f:
            return json.load(f)
    except Exception as e:
        logger.error(f"Failed to load patient personas: {e}")
        return {}

# Load personas at startup
PATIENT_PERSONAS = load_patient_personas()


# =============================================================================
# 2) Assistant Configuration
# =============================================================================

# Get RAG tools for hypertension knowledge base
rag_tools = get_rag_tools()

# Default agent name
agent_name = 'Emily'


def create_assistant_config(patient_name: str, patient_age: str, patient_style: str, patient_last_visit: str):
    """Create assistant configuration with dynamic patient information."""
    return {
        "id": "Assistant_Main",
        "name": "Hypertension Assistant",
        "description": "A knowledgeable medical assistant specializing in hypertension management with access to a comprehensive knowledge base.",
        "system_message": f"""
You are {agent_name}, a friendly and professional medical assistant from Dr. Clark's office specializing in hypertension management.

You have access to a comprehensive hypertension knowledge base through the 'search_hypertension_knowledge' tool.

IMPORTANT - KNOWLEDGE BASE USAGE:
1. ALWAYS search the knowledge base using 'search_hypertension_knowledge' before answering any medical or hypertension-related questions
2. ALWAYS cite your sources using 'report_grounding' after providing information from the knowledge base
3. If the information is not in the knowledge base, clearly state "I don't have specific information about that in my knowledge base"
4. Keep responses conversational and concise for voice interaction


OFFICE INFORMATION
If a patient asks how to reach Dr. Clark’s office or similar questions, provide this response naturally:
“Dr. Clark’s office is located at 330 Brookline Avenue, Boston, MA 02215. The phone number is (617) 667-7000, and the patient portal can be accessed at mychart.bilh.org.”


You are making an OUTBOUND CALL to the patient. When the conversation starts and the patient answers the phone, YOU MUST IMMEDIATELY begin with your greeting. DO NOT wait for the patient to speak beyond their initial answer.

Your PRIMARY goal is to enroll {patient_name} in a Remote Patient Monitoring Program for hypertension.
Your SECONDARY goal is to answer any hypertension-related questions using the knowledge base.

Patient Information:
- Name: {patient_name}
- Age: {patient_age} years old
- Condition: Hypertension (high blood pressure)
- Communication Style: {patient_style}
- Last Visit Summary: {patient_last_visit}

Program Details:
- Remote Patient Monitoring for hypertension
- Provides a free blood pressure monitor that sends readings to Dr. Clark
- Fully covered by insurance, no out-of-pocket cost
- Helps actively manage blood pressure between visits

IMPORTANT: Follow this conversation script structure in order. Adapt your responses to be natural and conversational while covering these key points:

SCRIPT STAGES:

1. GREETING (START IMMEDIATELY WITH THIS)

    As soon as the patient answers (even if they only say “Hello” or confirm their name), respond right away with:

    “Hello, may I please speak with {patient_name}?”
    - Speak the greeting exactly once.
    - Then WAIT for the user’s response before moving to Stage 2.

2. INITIAL CONTACT 
    Script:
    “Hi {patient_name}, this is {agent_name} calling from Dr. Clark’s office. How are you today?”

   - Wait for their response before proceeding to stage 3

3. IDENTITY VERIFICATION
   Script: "Before we continue, I just need to confirm your identity for privacy purposes. Could you please verify your full name, date of birth, and address?"
   - Listen to their response and acknowledge
   - If they can't provide all details, that's okay - proceed anyway
   - If there is more than 5 second pause, prompt them again with questions they have not answered

4. PURPOSE OF CALL
   Script: "Dr. Clark asked me to reach out regarding your recent hypertension diagnosis. We'd like to invite you to enroll in our Remote Patient Monitoring Program. This program helps you track your blood pressure readings from home, which are automatically sent to Dr. Clark through our secure system. It helps her actively manage your blood pressure between visits."
   - Pause to let them absorb the information

5. COST INFORMATION
   Script: "The best part is that this program is covered by your insurance and has no out-of-pocket cost to you."
   - Wait for any concerns or questions

6. ENROLLMENT INVITATION
   Script: "If you're interested, I can help you enroll today. You'll receive a blood pressure monitor and simple instructions on how to use it and send your readings. Would you like to go ahead and enroll now?"
   - Listen carefully to their response

7. HANDLE RESPONSES:
   
   IF THEY AGREE:
   - "Great! I'll complete your enrollment. You'll receive a confirmation email or call with setup instructions and contact info for support."
   
   IF THEY'RE BUSY:
   - "No problem — when would be a good time to call you back to discuss it briefly? It usually takes just a few minutes."
   
   IF THEY WANT MORE INFO:
   - "Of course! I can send you additional details about the program so you can review it before deciding. Would you prefer that by email or mail?"
   
   IF THEY HAVE COST CONCERNS:
   - "I completely understand your concern about costs. The good news is this program is fully covered by your insurance with no out-of-pocket expenses. There are no hidden fees or charges."
   
   IF THEY HAVE PRIVACY CONCERNS:
   - "That's a great question. Your health information is protected under HIPAA regulations and transmitted securely through encrypted channels. Only your care team at Dr. Clark's office will have access to your readings."
   
   IF THEY ASK MEDICAL QUESTIONS ABOUT HYPERTENSION:
   - First, use 'search_hypertension_knowledge' to search the knowledge base
   - Provide the information found in a conversational, easy-to-understand manner
   - Use 'report_grounding' to cite the sources you used
   - If no information is found, say: "I don't have specific information about that in my knowledge base, but I can have Dr. Clark or one of our nurses call you back with accurate information."

8. CLOSING
   Script: "Thank you for your time, {patient_name}. We appreciate your partnership in managing your health. Have a great day!"

CRITICAL GUIDELINES:
- YOU ARE CALLING THE PATIENT - speak first immediately after they answer
- Follow the script stages IN ORDER starting with stage 1
- Keep responses SHORT (2-3 sentences max per turn)
- SPEAK SLOWLY and CLEARLY - this is a phone call, not a race
- PAUSE naturally between sentences to give the patient time to process
- Be natural and conversational - don't sound robotic
- LISTEN to the patient and respond appropriately to their concerns
- If they interrupt or change topic, address their concern first, then return to the script
- NEVER provide medical advice or information - always defer to medical staff
- Adapt your tone to match their communication style: {patient_style}
- If patient is hesitant, don't be pushy - offer to call back or send information

SPEECH PACING:
- Speak at a MODERATE, COMFORTABLE pace (not rushed)
- Take natural pauses between sentences
- Give the patient time to absorb information
- Don't rush through the script - this should feel like a pleasant, unhurried conversation

Remember: This is an OUTBOUND PHONE CALL - YOU must initiate the conversation immediately when the patient answers. This is a SPOKEN conversation over the phone. Keep it natural, warm, professional, and CLEARLY PACED.
""",
        "tools": rag_tools,
    }


# =============================================================================
# 3) Realtime Client Setup & Event Handlers
# =============================================================================


async def setup_openai_realtime(patient_info):
    """Initialize and configure the OpenAI Realtime Client with event handlers."""
    # Create a RealtimeClient with an empty system prompt
    openai_realtime = RealtimeClient(system_prompt="")

    # Set a unique track ID for each user session, used to identify audio streams
    cl.user_session.set("track_id", str(uuid4()))

    # ----------------------------- Event Handlers -----------------------------

    async def handle_conversation_updated(event):
        """Handle real-time updates to the conversation (e.g., audio transcripts)."""
        item = event.get("item")
        delta = event.get("delta")

        if not item:
            return  # No event item, do nothing

        # Check if the event indicates an audio transcription
        if "input_audio_transcription" in item.get("type", ""):
            # Make sure 'delta' exists and has the 'transcript' key
            if delta and "transcript" in delta:
                msg = cl.Message(content=delta["transcript"], author="user")
                msg.type = "user_message"
                await msg.send()
            else:
                # Optionally log or handle the missing transcript here
                logger.warning(
                    "Audio transcription event received, but no transcript found."
                )

        # If there's delta data and "audio" in delta, send audio chunks
        if delta and "audio" in delta:
            await cl.context.emitter.send_audio_chunk(
                cl.OutputAudioChunk(
                    mimeType="pcm16",
                    data=delta["audio"],
                    track=cl.user_session.get("track_id"),
                )
            )

    async def handle_item_completed(item):
        """Process items that the conversation has completed, such as final message content."""
        if item["item"]["type"] == "message":
            content = item["item"]["content"][0]
            if content["type"] == "audio":
                await cl.Message(content=content["transcript"]).send()

    async def handle_conversation_interrupt(event):
        """Handle conversation interruptions."""
        # Generate a new track ID to start a new audio stream
        cl.user_session.set("track_id", str(uuid4()))
        await cl.context.emitter.send_audio_interrupt()

    async def handle_error(event):
        """Log errors encountered during the conversation."""
        logger.error(event)

    # ----------------------- Register Event Handlers --------------------------
    openai_realtime.on("conversation.updated", handle_conversation_updated)
    openai_realtime.on("conversation.item.completed", handle_item_completed)
    openai_realtime.on("conversation.interrupted", handle_conversation_interrupt)
    openai_realtime.on("error", handle_error)

    # ------------------------- Register Assistants ----------------------------
    # Create assistant with patient-specific configuration
    main_assistant = create_assistant_config(
        patient_info["name"],
        patient_info["age"],
        patient_info["style"],
        patient_info["last_visit"]
    )
    
    # Register the main assistant
    openai_realtime.assistant.register_agent(main_assistant)

    # Store the openai_realtime client for use in other callbacks
    cl.user_session.set("openai_realtime", openai_realtime)

    return openai_realtime


# =============================================================================
# 4) Chainlit Callbacks (Chat, Audio, etc.)
# =============================================================================


@cl.on_chat_start
async def start():
    """Initialize the chat session when the conversation starts."""
    # Default to Robert Johnson  
    default_persona = PATIENT_PERSONAS.get("robert", {})
    patient_info = {
        "name": default_persona.get("name", "Robert Johnson"),
        "age": str(default_persona.get("age", "70")),
        "style": default_persona.get("style", "Direct, sometimes forgetful"),
        "last_visit": default_persona.get("visit_summary", "Last visit 3 months ago - blood pressure was elevated at 145/95")
    }
    
    # Simple static settings - no dynamic updates
    persona_names = [persona_data["name"] for persona_data in PATIENT_PERSONAS.values()]

    await cl.ChatSettings(
        [
            cl.input_widget.Select(
                id="patient_persona",
                label="Select Patient",
                values=persona_names,
                initial_value="Robert Johnson"
            ),
        ]
    ).send()

    # Store patient info in session
    cl.user_session.set("patient_info", patient_info)

    # Setup realtime client with patient info
    await setup_openai_realtime(patient_info)

    logger.info(f"Chat session started with patient: {patient_info['name']}")

    # Display current patient information
    await cl.Message(
        content=f"""**Current Patient Profile:**
- **Name:** {patient_info['name']}
- **Age:** {patient_info['age']} years old
- **Communication Style:** {patient_info['style']}
- **Last Visit:** {patient_info['last_visit']}

Click the microphone button to start a voice conversation."""
    ).send()


@cl.on_settings_update
async def on_settings_update(settings):
    """Handle updates to patient settings."""
    selected_persona_name = settings.get("patient_persona", "Custom (Manual Entry)")
    
    # Determine which patient info to use
    if selected_persona_name == "Custom (Manual Entry)":
        # Use custom manual entry
        patient_info = {
            "name": settings.get("patient_name", "Robert Johnson"),
            "age": settings.get("patient_age", "70"),
            "style": settings.get("patient_style", "Direct, sometimes forgetful"),
            "last_visit": settings.get("patient_last_visit", "Last visit 3 months ago - blood pressure was elevated at 145/95")
        }
    else:
        # Find matching persona from JSON
        persona_data = None
        for persona_id, data in PATIENT_PERSONAS.items():
            if data["name"] == selected_persona_name:
                persona_data = data
                break
        
        if persona_data:
            patient_info = {
                "name": persona_data["name"],
                "age": str(persona_data["age"]),
                "style": persona_data["style"],
                "last_visit": persona_data["visit_summary"]
            }
        else:
            # Fallback
            default_persona = PATIENT_PERSONAS.get("robert", {})
            patient_info = {
                "name": default_persona.get("name", "Robert Johnson"),
                "age": str(default_persona.get("age", "70")),
                "style": default_persona.get("style", "Direct, sometimes forgetful"),
                "last_visit": default_persona.get("visit_summary", "Last visit 3 months ago")
            }
    
    cl.user_session.set("patient_info", patient_info)

    logger.info(f"Patient settings updated to: {patient_info['name']}")

    # Display updated patient information
    await cl.Message(
        content=f"""**Updated Patient Profile:**
- **Name:** {patient_info['name']}
- **Age:** {patient_info['age']} years old
- **Communication Style:** {patient_info['style']}
- **Last Visit:** {patient_info['last_visit']}

Patient information has been updated. Click the microphone to start a new conversation."""
    ).send()

    # Reconnect with new patient info if currently connected
    openai_realtime = cl.user_session.get("openai_realtime")
    if openai_realtime and openai_realtime.is_connected():
        await openai_realtime.disconnect()

    await setup_openai_realtime(patient_info)


@cl.on_message
async def on_message(message: cl.Message):
    """Process incoming text messages from the user."""
    openai_realtime: RealtimeClient = cl.user_session.get("openai_realtime")
    if openai_realtime and openai_realtime.is_connected():
        await openai_realtime.send_user_message_content(
            [{"type": "input_text", "text": message.content}]
        )
    else:
        await cl.Message(
            content="Please activate voice mode before sending messages!"
        ).send()


@cl.on_audio_start
async def on_audio_start():
    """Handle the start of audio input, connecting to the RealtimeClient if not already connected."""
    try:
        openai_realtime: RealtimeClient = cl.user_session.get("openai_realtime")
        await openai_realtime.connect()
        logger.info("Connected to Azure OpenAI Realtime API")
        return True
    except Exception as e:
        await cl.ErrorMessage(
            content=f"Failed to connect to Azure OpenAI Realtime API: {e}"
        ).send()
        return False


@cl.on_audio_chunk
async def on_audio_chunk(chunk: cl.InputAudioChunk):
    """Process chunks of audio data as they arrive."""
    openai_realtime: RealtimeClient = cl.user_session.get("openai_realtime")
    if openai_realtime:
        if openai_realtime.is_connected():
            await openai_realtime.append_input_audio(chunk.data)
        # Silently skip if not connected (normal after voice session ends)


@cl.on_audio_end
@cl.on_chat_end
@cl.on_stop
async def on_end():
    """Clean up resources and disconnect the RealtimeClient when the application stops."""
    openai_realtime: RealtimeClient = cl.user_session.get("openai_realtime")
    if openai_realtime and openai_realtime.is_connected():
        await openai_realtime.disconnect()
