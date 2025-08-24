SERVER_PORT :: 7891;
SERVER_ADDR :: "127.0.0.1";
MAX_CLIENTS :: 16;

g_is_server: bool = true;
g_is_client: bool = true;

networking_init :: () {
    // for now, -host will always initialize as both a client and a server
    g_is_server = g_program_args.host;
    g_is_client = true;

    if g_is_server {
        net_init_server();
    }
    if g_is_client {
        net_init_client();
    }
}

networking_deinit :: () {
    if g_is_client {
        net_deinit_client();
    }
    if g_is_server {
        net_deinit_server();
    }
}

net_init_server :: () {
    if !enet.initialize() {
        log_error("Failed to initialize enet");
        return;
    }

    log("Running as SERVER");
    address: enet.Address;
    address.host = enet.HOST_ANY;
    address.port = SERVER_PORT;

    host, success :=  enet.host_create(*address, MAX_CLIENTS, 10, 0, 0);
    if !success {
        log_error("Failed to create server.");
        return;
    }

    log("Server started...");
    g_server.host = host;
}

net_deinit_server :: () {
    enet.host_destroy(g_server.host);
    enet.deinitialize();
}

net_pump_server_events :: () {
    event: enet.Event;
    while enet.host_service(g_server.host, *event, 0) == .SUCCESS {
        if event.type == {
            case .CONNECT;
                log("Client connected on connection id %", event.peer.connect_id);
            case .RECEIVE;
                net_server_handle_packet(event.packet);
                enet.packet_destroy(event.packet);
            case .DISCONNECT;
                log("Client % disconnected", event.peer.connect_id);
            case .DISCONNECT_TIMEOUT;
                log("Client % timed out", event.peer.connect_id);
            case;
                unreachable();
        }
    }
}

net_init_client :: () {
    if !enet.initialize() {
        log_error("Failed to initialize enet");
        return;
    }

    log("Running as CLIENT");

    client, success := enet.host_create(null, 1, 10, 0, 0);
    if !success {
        log_error("Failed to create client.");
        return;
    }

    address := enet.get_host_ip_address(SERVER_ADDR);
    address.port = SERVER_PORT;

    server := enet.host_connect(client, *address, 1, 5);

    g_client.client = client;
    g_client.server = server;
}

net_deinit_client :: () {
    enet.host_destroy(g_client.client);
    enet.deinitialize();
}

net_pump_client_events :: () {
    event: enet.Event;
    while enet.host_service(g_client.client, *event, 0) == .SUCCESS {
        if event.type == {
            case .CONNECT;
                log("Connected to server");
                g_client.connected = true;
            case .RECEIVE;
                net_client_handle_packet(event.packet);
                enet.packet_destroy(event.packet);
            case .DISCONNECT;
                log("Disconnected from server");
                g_client.connected = false;
            case .DISCONNECT_TIMEOUT;
                log("Connection to server timed out");
                g_client.connected = false;
            case;
                unreachable();
        }
    }
}

net_server_handle_packet :: (packet: *enet.Packet) {

}

net_client_handle_packet :: (packet: *enet.Packet) {

}

Net_Server :: struct {
    host: *enet.Host;
}

Net_Client :: struct {
    client: *enet.Host;
    server: *enet.Peer;

    connected: bool;
}

g_server: Net_Server;
g_client: Net_Client;

#load "snapshot.jai";

enet :: #import "enet";
