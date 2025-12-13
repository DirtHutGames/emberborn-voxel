Net_Client :: struct {
    //client: *enet.Host;
    //server: *enet.Peer;
    client: *void;
    server: *void;
    client_id: u32;

    connected: bool;

    // #TODO: using a binary heap might be better here to store the snapshots so we can more easily find the highest/lowest indices..
    server_snapshots: Table(Tick, State_Snapshot);

    interp_timer: float;

    rtts: [64] float64;
    next_time_sync_index: s32;
    next_time_sync_at: float64;

    average_rtt: float64;
    last_known_server_time: float64;
    last_received_server_time_at: float64;
}

g_client: Net_Client;

// Number of buffered server ticks before the client starts interpolating.
// The client rendered-state will be up-to this many ticks behind the most recent received server snapshot.
// This gives the client a small buffer of snapshots which can be dropped before interpolation fails.
// Heavily inspired by Source_Engine `cl_interp`
// If set to 0 it will disable interpolation completely.
INTERP_BUFFER :: 2;

// Number of time sync requests needed to settle before starting any simulation
TIME_SYNCS_NEEDED_TO_SETTLE :: 8;
// Frequency of time sync packets when everything is smooth
TIME_SYNC_SETTLED_FREQUENCY :: 0.25;
// Frequency of time sync packets when recovering from instability
TIME_SYNC_FAST_FREQUENCY :: 0.05;

least_recent_snapshot_tick :: () -> bool, Tick {
    if g_client.server_snapshots.count == 0 then return false, 0;

    least_recent: Tick = TICK_MAX;
    for snapshot : g_client.server_snapshots {
        if snapshot.tick < least_recent then least_recent = snapshot.tick;
    }
    return true, least_recent;
}

most_recent_snapshot_tick :: () -> bool, Tick {
    if g_client.server_snapshots.count == 0 then return false, 0;

    most_recent: Tick = 0;
    for snapshot : g_client.server_snapshots {
        if snapshot.tick > most_recent then most_recent = snapshot.tick;
    }
    return true, most_recent;
}

oldest_snapshot_from_server :: () -> *State_Snapshot {
    exists, tick := least_recent_snapshot_tick();
    if !exists then return null;
    snapshot := table_find_pointer(*g_client.server_snapshots, tick);
    return snapshot;
}

net_client_handle_packet :: (packet: *ByteBuffer) {
    //packet_type: Packet_Type;
    //{
    //    // #todo: implement a way to peek into a byte buffer
    //    prev_cursor := packet.cursor;
    //    byte_buffer_read(packet, *packet_type);
    //    packet.cursor = prev_cursor;
    //}

    //if packet_type == {
    //    case .CLIENT_CONNECT;
    //        conn_info := decode_packet(packet, Client_Connect_Packet);
    //        log("Connected at server tick % with id %", conn_info.tick, conn_info.id);
    //        g_client.client_id = conn_info.id;

    //        g_time.current_fixed_tick = conn_info.tick;
    //        g_time.local_tick_offset = conn_info.tick;
    //    case .STATE;
    //        state := decode_packet(packet, State_Packet,, temp);
    //        log_verbose("Received new snapshot from server with tick number %", state.tick);

    //        if table_contains(*g_client.server_snapshots, state.tick) {
    //            log("Duplicate state for Tick(%)", state.tick);
    //            return;
    //        }

    //        // handle snapshots arriving out-of-order:
    //        exists, most_recent_tick := most_recent_snapshot_tick();
    //        if !exists || state.tick > most_recent_tick {
    //            // Update the current client render state if the new snapshot is the most recent:

    //            // the client always renders the world INTERP_BUFFER snapshots behind the most recent server snapshot
    //            // If interpolation is enabled, the client will interpolate towards the most recent from that starting point.
    //            //if previous_snapshot_from_server() {
    //            //    log_verbose("Applying snapshot %", previous_snapshot_from_server().tick);
    //            //    apply_snapshot(*g_world, previous_snapshot_from_server());
    //            //}
    //            //// only reset the
    //            //g_client.interp_timer = 0;
    //        } else {
    //            log("Detected out of order snapshots:");
    //            log("    Received Tick(%)", state.tick);
    //            log("    Previous last snapshot Tick(%)", most_recent_tick);
    //        }

    //        current_snapshot := table_add(*g_client.server_snapshots, state.tick, .{},, global_allocator);
    //        current_snapshot.* = from_packet(state);
    //        g_client.last_known_server_time = current_snapshot.timestamp;
    //        g_client.last_received_server_time_at = seconds_since_init();
    //    case .TIME_SYNC;
    //        time_sync := decode_packet(packet, Time_Sync_Packet);
    //        rtt := seconds_since_init() - time_sync.timestamp;

    //        if g_client.next_time_sync_index == TIME_SYNCS_NEEDED_TO_SETTLE {
    //            // fill the remainder of the rtt window with duplicates of the settled values
    //            for TIME_SYNCS_NEEDED_TO_SETTLE..g_client.rtts.count-1 {
    //                settled := g_client.rtts[it % TIME_SYNCS_NEEDED_TO_SETTLE];
    //                g_client.rtts[it] = settled;
    //            }
    //        }

    //        g_client.rtts[g_client.next_time_sync_index % g_client.rtts.count] = rtt;
    //        g_client.next_time_sync_index += 1;

    //        // #TODO: rolling mean
    //        g_client.average_rtt = 0;
    //        for g_client.rtts {
    //            g_client.average_rtt += it / g_client.rtts.count;
    //        }
    //    case .INVALID;
    //        unreachable();
    //    case;
    //}
}

net_init_client :: () {
    //if !enet.initialize() {
    //    log_error("Failed to initialize enet");
    //    return;
    //}

    //log("Running as CLIENT");

    //client, success := enet.host_create(null, 1, 10, 0, 0);
    //if !success {
    //    log_error("Failed to create client.");
    //    return;
    //}

    //address := enet.get_host_ip_address(SERVER_ADDR);
    //address.port = SERVER_PORT;

    //server := enet.host_connect(client, address, 1, 5);

    //g_client.client = client;
    //g_client.server = server;
}

net_deinit_client :: () {
    //enet.host_destroy(g_client.client);
    //enet.deinitialize();
}

net_pump_client_events :: () {
    //event: enet.Event;
    //while enet.host_service(g_client.client, *event, 0,, global_allocator) == .SUCCESS {
    //    if event.type == {
    //        case .CONNECT;
    //            log("Connected to server");
    //            g_client.connected = true;
    //        case .RECEIVE;
    //            scoped_temp_alloc(scratch_arena);
    //            packet := deserialize_packet(event.packet,, arena_allocator(scratch_arena));

    //            net_client_handle_packet(*packet);
    //            enet.packet_destroy(event.packet,, global_allocator);
    //        case .DISCONNECT;
    //            log("Disconnected from server");
    //            g_client.connected = false;
    //        case .DISCONNECT_TIMEOUT;
    //            log("Connection to server timed out");
    //            g_client.connected = false;
    //        case;
    //            unreachable();
    //    }
    //}
}

time_sync_request :: () {
    time_sync := Time_Sync_Packet.{ timestamp = seconds_since_init() };
    if g_client.next_time_sync_index > TIME_SYNCS_NEEDED_TO_SETTLE {
        g_client.next_time_sync_at = time_sync.timestamp + TIME_SYNC_SETTLED_FREQUENCY;
    } else {
        g_client.next_time_sync_at = time_sync.timestamp + TIME_SYNC_FAST_FREQUENCY;
    }
    client_to_server(*time_sync);
}

client_to_server :: (data: *$Packet_Type) {
//client_to_server :: (data: *$Packet_Type, packet_flags: enet.Packet_Flags = .RELIABLE) {
    //scoped_temp_alloc(scratch_arena);
    //raw_data := serialize_packet(data,, arena_allocator(scratch_arena));
    //packet := enet.packet_create(raw_data.buff.data, raw_data.buff.count, packet_flags,, global_allocator);
    //enet.peer_send(g_client.server, 0, packet,, global_allocator);
}
