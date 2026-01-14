# Google Menubar Messages
Allows you to run google messages web view from the macbook menu bar. 
Handles simple notifications as well.

## Building MenubarMessages (No Developer Account Required)

These instructions explain how to build **MenubarMessages** locally using Xcode.  
You **do not need** an Apple Developer account, code signing, or notarization.

---

### Requirements

- macOS
- Xcode (latest version recommended)

---

### Build Instructions (Archive Method)

1. **Clone the repository**
   ```bash
    git clone https://github.com/bkelley361/Google-Menubar-Messages.git
    cd Google-Menubar-Messages
   ```
2. **Open the project in Xcode**
    - Open MenubarMessages.xcodeproj
3. **Select the target and destination**
    - In the Xcode toolbar, select: MenubarMessages > My Mac
4. **Archive the Project**
    - In Xcode, go to: Product -> Archive
5. **Export the App**
    - When the organizer opens, select the archive
    - Click **Distribute App**
    - Choose **Copy App**
    - Export the `.app` file to a folder on your Mac
6. **Run the App**
    - Double-click the exported `.app`
    - The app will appear in the macOS menu bar 
