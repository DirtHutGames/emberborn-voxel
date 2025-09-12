Net_Client :: struct {
    client: *enet.Host;
    server: *enet.Peer;
    client_id: u32;

    connected: bool;

    server_snapshots: [2] State_Snapshot;
}

g_client: Net_Client;

current_snapshot_from_server :: () -> *State_Snapshot {
    return *g_client.server_snapshots[g_time.current_fixed_tick % 2];
}

previous_snapshot_from_server :: () -> *State_Snapshot {
    return *g_client.server_snapshots[(g_time.current_fixed_tick - 1) % 2];
}

net_client_handle_packet :: (raw_packet: *enet.Packet) {
    packet := deserialize_packet(raw_packet);
    packet_type: Packet_Type;
    {
        // #todo: implement a way to peek into a byte buffer
        prev_cursor := packet.cursor;
        byte_buffer_read(*packet, *packet_type);
        packet.cursor = prev_cursor;
    }

    if packet_type == {
        case .CLIENT_CONNECT;
            conn_info := decode_packet(*packet, Client_Connect_Packet);
            log("Connected at server tick % with id %", conn_info.tick, conn_info.id);
            g_client.client_id = conn_info.id;
            // #todo: initialize the current server tick
        case .STATE;
            state := decode_packet(*packet, State_Packet,, temp);
            current_snapshot := current_snapshot_from_server();

            free_snapshot(current_snapshot);

            current_snapshot.* = from_packet(*state);
            apply_snapshot(*g_world, current_snapshot);
        case .INVALID;
            unreachable();
        case;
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

client_to_server :: (data: *$Packet_Type, packet_flags: enet.Packet_Flags = .RELIABLE) {
    raw_data := serialize_packet(data,, temp);
    packet := enet.packet_create(raw_data.buff.data, raw_data.buff.count, packet_flags);
    enet.peer_send(g_client.server, 0, packet);
}
