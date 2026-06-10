import boto3
from botocore.exceptions import ClientError

# Initialize AWS Connect client
connect = boto3.client('connect', region_name='us-east-1')

# Configuration
instance_id = "9359b403-e988-4f37-9559-9f8cb7a22e5e"
contact_flow_id = "0d32e2bf-1557-4a5b-bed8-5fe748046cef"  # Simple Outbound Call (custom flow for outbound calls)
destination_number = "+15088081334"   # Your actual phone number
source_number = "+18337700622"        # Must be one of your claimed AWS Connect numbers


def start_outbound_call(destination=None, attributes=None):
    """
    Start an outbound voice call through Amazon Connect.
    
    Args:
        destination: Phone number to call (defaults to destination_number)
        attributes: Dictionary of attributes to pass to the contact flow
    
    Returns:
        Response dict with ContactId if successful, None if failed
    """
    phone = destination or destination_number
    attrs = attributes or {
        "PatientName": "John Doe",
        "Reason": "Appointment Reminder"
    }
    
    try:
        response = connect.start_outbound_voice_contact(
            DestinationPhoneNumber=phone,
            ContactFlowId=contact_flow_id,
            InstanceId=instance_id,
            SourcePhoneNumber=source_number,
            Attributes=attrs
        )
        
        contact_id = response['ContactId']
        
        print(f"✅ Outbound call queued successfully!")
        print(f"📞 Calling: {phone}")
        print(f"🆔 Contact ID: {contact_id}")
        print(f"\n⚠️  NOTE: Call queued ≠ call received!")
        print(f"   Check call status with: check_contact_status('{contact_id}')")
        
        return response
        
    except ClientError as e:
        print(f"❌ Error starting outbound call: {e}")
        return None


def check_contact_status(contact_id):
    """Check the status of a contact to see if call was actually made."""
    try:
        # Get contact details
        response = connect.describe_contact(
            InstanceId=instance_id,
            ContactId=contact_id
        )
        
        contact = response['Contact']
        
        print(f"\n=== Contact Status ===")
        print(f"Contact ID: {contact_id}")
        print(f"Initiation Method: {contact.get('InitiationMethod', 'N/A')}")
        print(f"Channel: {contact.get('Channel', 'N/A')}")
        
        if 'DisconnectTimestamp' in contact:
            print(f"Status: DISCONNECTED ❌")
            print(f"Disconnected at: {contact['DisconnectTimestamp']}")
        elif 'ConnectedToAgentTimestamp' in contact:
            print(f"Status: CONNECTED ✅")
        else:
            print(f"Status: IN PROGRESS ⏳")
        
        print(f"=====================\n")
        
        return contact
        
    except ClientError as e:
        print(f"❌ Error checking contact: {e}")
        return None


def get_contact_flow_details():
    """Show what the current contact flow actually does."""
    try:
        response = connect.describe_contact_flow(
            InstanceId=instance_id,
            ContactFlowId=contact_flow_id
        )
        
        flow = response['ContactFlow']
        
        print(f"\n=== Contact Flow Details ===")
        print(f"Name: {flow['Name']}")
        print(f"Type: {flow['Type']}")
        print(f"Description: {flow.get('Description', 'N/A')}")
        print(f"============================\n")
        
        print("⚠️  IMPORTANT: This is a SAMPLE flow!")
        print("   Sample flows are designed for INBOUND calls, not outbound.")
        print("   They may not actually place the call to the customer.")
        print("\n💡 SOLUTION: Create a custom contact flow:")
        print("   1. Go to Amazon Connect Console")
        print("   2. Routing → Contact flows → Create contact flow")
        print("   3. Add blocks:")
        print("      - Play prompt (optional greeting)")
        print("      - Transfer to phone number OR")
        print("      - Invoke Lambda function (for AI integration)")
        print("      - Disconnect")
        print("   4. Publish and update contact_flow_id in this script")
        
        return flow
        
    except ClientError as e:
        print(f"❌ Error getting flow details: {e}")
        return None


if __name__ == "__main__":
    print("🔍 Diagnosing outbound call issue...\n")
    
    # First, check what the contact flow does
    print("Step 1: Checking contact flow configuration...")
    get_contact_flow_details()
    
    # Make the call
    print("\nStep 2: Attempting to place call...")
    response = start_outbound_call()
    
    if response:
        contact_id = response['ContactId']
        
        # Wait a moment for call to process
        import time
        print("\nStep 3: Waiting 3 seconds for call to process...")
        time.sleep(3)
        
        # Check status
        print("Step 4: Checking call status...")
        check_contact_status(contact_id)
