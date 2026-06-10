# Fix: Outbound Calls Not Reaching Phone

## Problem Identified ✅

Your calls are **immediately disconnecting** because you're using **"Sample inbound flow"** which is designed for inbound calls, not outbound. It doesn't actually call the customer.

### Current Status
```
✅ API accepts the call request
❌ Call disconnects immediately (within 1 second)
❌ Customer never receives the call
```

## Solution: Create Proper Outbound Contact Flow

You need to create a contact flow specifically for outbound calls that actually calls the customer.

### Option 1: Use AWS Console (Recommended - Easiest)

#### Step 1: Open Amazon Connect Console
1. Go to [AWS Connect Console](https://console.aws.amazon.com/connect/)
2. Click on your instance: `9359b403-e988-4f37-9559-9f8cb7a22e5e`
3. Click **"Open contact center"** (blue button)

#### Step 2: Create New Contact Flow
1. In the left menu, go to **Routing → Contact flows**
2. Click **"Create contact flow"** (top right)
3. Give it a name: **"Simple Outbound Call"**

#### Step 3: Add Blocks to Flow

**Drag and drop these blocks in order:**

1. **Play prompt** block
   - Type: Text-to-speech
   - Text: "Hello, this is a test call from Amazon Connect. Thank you for your time."
   - Connect **Entry point** → **Play prompt**

2. **Disconnect** block
   - Connect **Play prompt** → **Disconnect**

**Visual layout:**
```
[Entry point] → [Play prompt] → [Disconnect]
```

#### Step 4: Save and Publish
1. Click **"Save"** (top right)
2. Click **"Publish"** (top right)
3. **Copy the flow ID from the URL** (it will look like: `arn:aws:connect:us-east-1:ACCOUNT:instance/INSTANCE_ID/contact-flow/FLOW_ID`)
4. Extract just the FLOW_ID part (last segment after `/contact-flow/`)

#### Step 5: Update connect.py
```python
contact_flow_id = "YOUR_NEW_FLOW_ID_HERE"  # Replace with the ID from step 4
```

#### Step 6: Test
```bash
python connect.py
```

You should now receive the call on your phone! 📞

---

### Option 2: Import Flow from JSON (Faster but requires AWS CLI)

#### Using AWS CLI:

1. **Import the flow:**
```bash
aws connect create-contact-flow \
    --instance-id 9359b403-e988-4f37-9559-9f8cb7a22e5e \
    --name "Simple Outbound Call" \
    --type CONTACT_FLOW \
    --content file://simple-outbound-flow.json \
    --region us-east-1
```

2. **Get the flow ID from the response:**
```json
{
    "ContactFlowId": "12345678-1234-1234-1234-123456789012",
    "ContactFlowArn": "arn:aws:connect:..."
}
```

3. **Update connect.py:**
```python
contact_flow_id = "12345678-1234-1234-1234-123456789012"  # Use the ID from step 2
```

4. **Test:**
```bash
python connect.py
```

---

### Option 3: Quick Test with Existing Flow

If you just want to test quickly, you can use the **"Sample disconnect flow"** which should work:

```python
contact_flow_id = "0cf33062-1e12-44a0-acb9-ec0e2808ead8"  # Sample disconnect flow
```

This flow should at least ring your phone before disconnecting.

---

## What Makes a Good Outbound Contact Flow?

A proper outbound contact flow needs:

### Minimum Required:
- ✅ **Play prompt** or **Get customer input** (something that talks to the customer)
- ✅ **Disconnect** (to end the call cleanly)

### For Production:
- ✅ **Play prompt** with greeting
- ✅ **Invoke AWS Lambda** (for AI/dynamic content)
- ✅ **Get customer input** (for interactive responses)
- ✅ **Transfer to queue** (if connecting to human agents)
- ✅ **Disconnect**

### Sample Outbound Flow for AI Calls:

```
[Entry point]
    ↓
[Play greeting] "Hello, may I speak with [Name]?"
    ↓
[Invoke Lambda] → Connect to OpenAI Realtime API
    ↓
[Get customer input] → Capture responses
    ↓
[Check conditions] → Did customer engage?
    ↓
[Transfer to agent] OR [Disconnect]
```

---

## Common Issues and Fixes

### Issue 1: Call queued but immediately disconnects
**Cause:** Using sample inbound flow  
**Fix:** Create proper outbound flow (see above)

### Issue 2: Call queued but phone doesn't ring
**Cause:** Contact flow has no blocks that actually call out  
**Fix:** Ensure flow has "Play prompt" or "Get customer input" blocks

### Issue 3: Can't hear anything when phone rings
**Cause:** No audio blocks in flow  
**Fix:** Add "Play prompt" block with greeting message

### Issue 4: Call connects but disconnects after 1 second
**Cause:** Flow reaches Disconnect block too quickly  
**Fix:** Add more blocks before Disconnect (play prompt, get input, etc.)

---

## Verification Checklist

After creating your contact flow, verify:

- [ ] Flow type is **CONTACT_FLOW** (not OUTBOUND_WHISPER)
- [ ] Flow has at least one **Play prompt** or **Get customer input** block
- [ ] Flow is **Published** (not just saved)
- [ ] You have the correct **flow ID** in connect.py
- [ ] Destination phone number is correct (+16175551234)
- [ ] Source phone number is one of your Connect numbers (+18337700622)

---

## Testing Script

Run this to verify your setup:

```bash
cd 01-getting-started-function-calling
python connect.py
```

Expected output:
```
✅ Outbound call queued successfully!
📞 Calling: +16175551234
🆔 Contact ID: xxxxx

Status: CONNECTED ✅  # This means the call reached the customer!
```

If you see `Status: DISCONNECTED ❌` within 3 seconds, the flow still needs fixing.

---

## Next Steps After Fixing

Once you can successfully receive calls, you can:

1. **Add AI Integration** - Use the existing `realtime2.py` for OpenAI conversations
2. **Customize greeting** - Change the prompt text in the flow
3. **Add Lambda function** - For dynamic, personalized calls
4. **Enable media streaming** - For real-time audio processing

See `CONNECT_INTEGRATION_GUIDE.md` for full AI integration details.
