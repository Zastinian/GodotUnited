# Godot United

An **experimental** plugin for real-time collaboration over the network for Godot Engine.

> [!CAUTION]
> Never EVER join or host projects to people you don't trust.
> Your project can be very easily stolen and someone can remotely execute malicious code with tool scripts.

## Features

- **Host and join** collaborative editing sessions over the network
- **Real-time synchronization** of node properties, scene tree changes, and project files
- **Presence system** with cursor tracking (2D, 3D, and script editor)
- **Password protection** and optional host approval for incoming connections
- **Conflict resolution** using vector clocks for concurrent edits
- **In-editor UI** with a toolbar panel for managing sessions and participants

## Installation

First create a folder called `addons` in your project's directory.

### Getting the plugin

> [!NOTE]
> As the plugin is not fully released, you're going to download the **current state of development** which may be unstable.

#### With Git (recommended)

Open the terminal in your `addons` folder, then run:
```
git clone https://github.com/Zastinian/GodotUnited.git
```

Then proceed to the [enabling section](#enabling).

#### Manual download

1. [Download the source code](https://github.com/Zastinian/GodotUnited/archive/refs/heads/main.zip) zip.
2. Extract the zip contents into your `addons` folder.
3. Rename `GodotUnited-main` to `GodotUnited`. **This is important.**

The structure should look like this:
```
yourProject/
  addons/
    GodotUnited/
      src/
        core/
        models/
        protocol/
        sync/
        ui/
      plugin.cfg
```

### Enabling

1. Click on **Project** on the top-left toolbar.
2. Go to **Project settings**.
3. Go to the **Plugins** tab.
4. Enable **Godot United**.

## Usage

Once the plugin is enabled, a toolbar button will appear in the editor. Click it to open the collaboration panel where you can host or join sessions.

### Hosting

Configure a port (and optionally a password) in the panel, then start hosting. Other users can connect to your IP address and port.

### Joining

Enter the host's IP address, port, and password (if required), then connect. The plugin will sync the project state from the host before enabling real-time collaboration.

## License

See [LICENSE](LICENSE) for details.
