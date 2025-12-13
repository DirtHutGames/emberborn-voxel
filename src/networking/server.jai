Net_Server :: struct {
    //host: *enet.Host;
    host: *void;

    state_snapshots: [2] State_Snapshot;
}

g_server: Net_Server;

current_snapshot_on_server :: () -> *State_Snapshot {
    return *g_server.state_snapshots[g_time.current_fixed_tick % 2];
}

previous_snapshot_on_server :: () -> *State_Snapshot {
    return *g_server.state_snapshots[(g_time.current_fixed_tick - 1) % 2];
}

net_server_handle_packet :: (client: *void, raw_packet: *void) {
//net_server_handle_packet :: (client: *enet.Peer, raw_packet: *enet.Packet) {
    //scoped_temp_alloc(scratch_arena);
    //packet := deserialize_packet(raw_packet,, arena_allocator(scratch_arena));
    //packet_type: Packet_Type;
    //{
    //    // #todo: implement a way to peek into a byte buffer
    //    prev_cursor := packet.cursor;
    //    byte_buffer_read(*packet, *packet_type);
    //    packet.cursor = prev_cursor;
    //}

    //if packet_type == {
    //    case .PLAYER_INPUT;
    //        player_input := decode_packet(packet, Player_Input_Packet);
    //        player_id := client.connect_id;
    //        for player : each_entity(*g_world, Player) {
    //            if player.replication.controlled_by == player_id {
    //                player.move_input = player_input.move_input;
    //            }
    //        }
    //    case .TIME_SYNC;
    //        player_time := decode_packet(packet, Time_Sync_Packet);
    //        time_sync_respond(client, *player_time);
    //    case .INVALID;
    //        unreachable();
    //    case;
    //}
}

net_init_server :: () {
    //if !enet.initialize() {
    //    log_error("Failed to initialize enet");
    //    return;
    //}

    //log("Running as SERVER");
    //address: enet.Address;
    //address.host = enet.HOST_ANY;
    //address.port = SERVER_PORT;

    //host, success :=  enet.host_create(*address, MAX_CLIENTS, 10, 0, 0);
    //if !success {
    //    log_error("Failed to create server.");
    //    return;
    //}

    //log("Server started...");
    //g_server.host = host;
}

net_deinit_server :: () {
    //enet.host_destroy(g_server.host);
    //enet.deinitialize();
}

net_pump_server_events :: () {
    //event: enet.Event;
    //while enet.host_service(g_server.host, *event, 0,, global_allocator) == .SUCCESS {
    //    if event.type == {
    //        case .CONNECT;
    //            handle_new_client(event.peer);
    //        case .RECEIVE;
    //            net_server_handle_packet(event.peer, event.packet);
    //            enet.packet_destroy(event.packet,, global_allocator);
    //        case .DISCONNECT;
    //            log("Client % disconnected", event.peer.connect_id);
    //        case .DISCONNECT_TIMEOUT;
    //            log("Client % timed out", event.peer.connect_id);
    //        case;
    //            unreachable();
    //    }
    //}
}

server_to_client :: (data: *$Packet_Type, client: *void) {
//server_to_client :: (data: *$Packet_Type, client: *enet.Peer, packet_flags: enet.Packet_Flags = .RELIABLE) {
    //scoped_temp_alloc(scratch_arena);
    //raw_data := serialize_packet(data,, arena_allocator(scratch_arena));
    //packet := enet.packet_create(raw_data.buff.data, raw_data.buff.count, packet_flags,, global_allocator);
    //enet.peer_send(client, 0, packet,, global_allocator);
}

server_broadcast :: (data: *$Packet_Type) {
//server_broadcast :: (data: *$Packet_Type, packet_flags: enet.Packet_Flags = .RELIABLE) {
    //scoped_temp_alloc(scratch_arena);
    //raw_data := serialize_packet(data,, arena_allocator(scratch_arena));
    //packet := enet.packet_create(raw_data.buff.data, raw_data.buff.count, packet_flags,, global_allocator);
    //enet.host_broadcast(g_server.host, 0, packet,, global_allocator);
}

#scope_file

time_sync_respond :: (client: *void, time_sync: *Time_Sync_Packet) {
//time_sync_respond :: (client: *enet.Peer, time_sync: *Time_Sync_Packet) {
    server_to_client(time_sync, client);
}

handle_new_client :: (client: *void) {
//handle_new_client :: (client: *enet.Peer) {
    //log("Client connected on connection id %", client.connect_id);

    //// Tell the client what the current server tick is:
    //packet := Client_Connect_Packet.{
    //    tick = g_time.current_fixed_tick,
    //    id = client.connect_id,
    //};
    //server_to_client(*packet, client, .RELIABLE);

    //spawn_player(*g_world, client.connect_id);

    //snapshot := create_snapshot(*g_world);
    //snapshot_packet := to_packet(*snapshot,, temp);
    //snapshot_packet.is_delta = false;
    //snapshot_packet.tick = g_time.current_fixed_tick;

    //server_to_client(*snapshot_packet, client, .RELIABLE);
}
