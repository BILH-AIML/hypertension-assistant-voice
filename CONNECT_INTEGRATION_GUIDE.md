# Amazon Connect Integration Guide

## Problem Solved ✅

**Issue:** `start_outbound_voice_contact` was failing with error:
```
InvalidParameterException: ContactFlow type is invalid
```

**Root Cause:** The API requires a **CONTACT_FLOW** type, not an **OUTBOUND_WHISPER** type.

**Solution:** Updated `contact_flow_id` from the "Default outbound" (OUTBOUND_WHISPER) to "Sample inbound flow" (CONTACT_FLOW).

## Key Learnings

### Amazon Connect Contact Flow Types

| Type | Purpose | Use with start_outbound_voice_contact? |
|------|---------|---------------------------------------|
| **CONTACT_FLOW** | Standard call flows | ✅ YES - This is what you need! |
| **OUTBOUND_WHISPER** | Agent whisper messages | ❌ NO - Despite the name |
| **AGENT_WHISPER** | Whisper to agents | ❌ NO |
| **CUSTOMER_WHISPER** | Whisper to customers | ❌ NO |
| **AGENT_HOLD** | Agent hold music | ❌ NO |
| **CUSTOMER_HOLD** | Customer hold music | ❌ NO |
| **CUSTOMER_QUEUE** | Queue flows | ❌ NO |
| **QUEUE_TRANSFER** | Queue transfers | ❌ NO |

## Current Configuration

```python
instance_id = "9359b403-e988-4f37-9559-9f8cb7a22e5e"
contact_flow_id = "8c9e53ae-6709-4863-b281-1f8336a31519"  # CONTACT_FLOW type ✅
destination_number = "+16175551234"
source_number = "+18337700622"
```

## Next Steps: Integrating with OpenAI Realtime API

### Architecture Overview

```
Phone Call → Amazon Connect → Kinesis Video Stream → Lambda → OpenAI Realtime API
                                    ↓                    ↑              ↓
                              Real-time Audio ←─── Processing ←─── AI Response
```

### Components Needed

1. **Amazon Connect Contact Flow** (✅ Done)
   - Use CONTACT_FLOW type
   - Add "Start media streaming" block
   - Configure Kinesis Video Stream output

2. **Kinesis Video Stream**
   - Captures real-time audio from Connect
   - Provides audio chunks to Lambda

3. **AWS Lambda Function**
   - Processes audio from Kinesis
   - Connects to OpenAI Realtime API via WebSocket
   - Handles audio format conversion
   - Sends AI responses back to Connect

4. **OpenAI Realtime Integration**
   - Use existing `RealtimeClient` from `realtime2.py`
   - Convert audio formats (μ-law 8kHz ↔ PCM16 24kHz)
   - Handle bidirectional audio streaming

### Step-by-Step Implementation

#### Step 1: Create Custom Contact Flow

1. Go to Amazon Connect Console
2. Navigate to **Routing → Contact flows**
3. Click **Create contact flow**
4. Add these blocks:
   - **Start media streaming** → Configure Kinesis Video Stream
   - **Play prompt** (optional greeting)
   - **Invoke AWS Lambda** → Call your processing Lambda
   - **Disconnect/hang up**
5. **Publish** the flow
6. Copy the flow ID

#### Step 2: Set Up Kinesis Video Stream

```python
import boto3

kinesis_video = boto3.client('kinesisvideo')

stream_response = kinesis_video.create_stream(
    StreamName="connect-realtime-audio",
    MediaType='audio/L16; rate=8000; channels=1',
    DataRetentionInHours=1
)
```

#### Step 3: Create Lambda Function

Create `lambda_function.py`:

```python
import asyncio
import boto3
from realtime2 import RealtimeClient  # Your existing code!

class ConnectRealtimeHandler:
    def __init__(self):
        self.realtime_client = RealtimeClient(
            system_prompt="You are making an outreach call..."
        )
        
    async def process_call(self, event):
        # Connect to OpenAI Realtime
        await self.realtime_client.connect()
        
        # Process audio from Kinesis Video Stream
        audio_stream = self.get_audio_stream(event)
        
        async for audio_chunk in audio_stream:
            # Convert Connect audio → OpenAI format
            pcm_audio = self.convert_audio(audio_chunk)
            
            # Send to OpenAI (same as your current app!)
            await self.realtime_client.append_input_audio(pcm_audio)
        
    def convert_audio(self, connect_audio):
        # μ-law 8kHz → PCM16 24kHz
        import audioop
        linear = audioop.ulaw2lin(connect_audio, 2)
        return self.resample(linear, 8000, 24000)

def lambda_handler(event, context):
    handler = ConnectRealtimeHandler()
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    
    try:
        result = loop.run_until_complete(handler.process_call(event))
        return {"statusCode": 200, "body": result}
    finally:
        loop.close()
```

#### Step 4: Deploy Lambda

```bash
# Package dependencies
pip install -t package/ boto3 websockets numpy

# Add your code
cp realtime2.py package/
cp assistant_service.py package/
cp lambda_function.py package/

# Create deployment package
cd package && zip -r ../lambda.zip . && cd ..

# Deploy
aws lambda create-function \
    --function-name connect-realtime-processor \
    --runtime python3.11 \
    --handler lambda_function.lambda_handler \
    --role arn:aws:iam::ACCOUNT:role/lambda-execution-role \
    --zip-file fileb://lambda.zip \
    --timeout 300 \
    --memory-size 1024
```

#### Step 5: Update Contact Flow

Add Lambda invocation to your contact flow:
- Block type: **Invoke AWS Lambda function**
- Function ARN: Your Lambda function ARN
- Timeout: 8 seconds

#### Step 6: Test End-to-End

```python
# Use your updated connect.py
python connect.py
```

### Audio Format Conversion

```python
import audioop
import numpy as np

def connect_to_openai_audio(mulaw_8khz):
    """Convert Connect audio to OpenAI format."""
    # Step 1: μ-law to linear PCM
    linear_pcm = audioop.ulaw2lin(mulaw_8khz, 2)
    
    # Step 2: Resample 8kHz → 24kHz
    # (You'll need a resampling library like scipy or librosa)
    from scipy import signal
    resampled = signal.resample(
        np.frombuffer(linear_pcm, dtype=np.int16),
        len(linear_pcm) * 3  # 8kHz * 3 = 24kHz
    )
    
    return resampled.astype(np.int16).tobytes()

def openai_to_connect_audio(pcm16_24khz):
    """Convert OpenAI audio back to Connect format."""
    # Step 1: Resample 24kHz → 8kHz
    from scipy import signal
    resampled = signal.resample(
        np.frombuffer(pcm16_24khz, dtype=np.int16),
        len(pcm16_24khz) // 3
    )
    
    # Step 2: Linear PCM to μ-law
    return audioop.lin2ulaw(resampled.astype(np.int16).tobytes(), 2)
```

## Reusing Your Existing Code

**Good news:** Most of your existing code from `01-getting-started-function-calling` can be reused!

### What to Keep (No Changes)
- ✅ `realtime2.py` - Complete reuse
- ✅ `assistant_service.py` - Complete reuse
- ✅ `rag_tools.py` - Complete reuse (if you want knowledge base in calls)

### What to Adapt
- 🔄 `chat.py` → `lambda_function.py` (Replace Chainlit with Connect)
- 🆕 Add audio format conversion utilities

### Example: Reusing Your RealtimeClient

```python
# Your existing code works perfectly!
from realtime2 import RealtimeClient

# Same initialization as chat.py
realtime_client = RealtimeClient(system_prompt=your_prompt)
await realtime_client.connect()

# Same event handlers
@realtime_client.on('conversation.updated')
async def handle_ai_response(event):
    if 'audio' in event.get('delta', {}):
        # Send audio back to Connect
        await send_to_connect(event['delta']['audio'])

# Same tool handling
from assistant_service import AssistantService
assistant = AssistantService()
realtime_client.assistant.register_agent(your_assistant_config)
```

## Testing Checklist

- [x] Fixed contact flow type issue
- [x] Successfully made outbound call
- [ ] Set up Kinesis Video Stream
- [ ] Create Lambda function
- [ ] Test audio streaming from Connect
- [ ] Integrate OpenAI Realtime API
- [ ] Test bidirectional audio
- [ ] Test tool/function calling during calls
- [ ] Add error handling and logging
- [ ] Deploy to production

## Useful Commands

```bash
# Test outbound call
python connect.py

# Check Lambda logs
aws logs tail /aws/lambda/connect-realtime-processor --follow

# List contact flows
aws connect list-contact-flows --instance-id YOUR_INSTANCE_ID

# Describe specific flow
aws connect describe-contact-flow \
    --instance-id YOUR_INSTANCE_ID \
    --contact-flow-id YOUR_FLOW_ID
```

## Resources

- [Amazon Connect API Reference](https://docs.aws.amazon.com/connect/latest/APIReference/Welcome.html)
- [Kinesis Video Streams](https://docs.aws.amazon.com/kinesisvideostreams/latest/dg/what-is-kinesis-video.html)
- [OpenAI Realtime API](https://platform.openai.com/docs/guides/realtime)
- [Your existing chat.py](./chat.py) - Reference for conversation logic

## Support

For questions or issues:
1. Check AWS Connect CloudWatch logs
2. Review Lambda function logs
3. Test components individually
4. Refer to your working `chat.py` for conversation logic
