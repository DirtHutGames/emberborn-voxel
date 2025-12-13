Packet_Type :: enum {
    INVALID         :: 0;
    CLIENT_CONNECT  :: 1;
    STATE           :: 2;
    PLAYER_INPUT    :: 3;
    TIME_SYNC       :: 4;
}


Client_Connect_Packet :: struct {
    PACKET_TYPE :: Packet_Type.CLIENT_CONNECT;

    tick: Tick;
    id: u32;
}

Time_Sync_Packet :: struct {
    PACKET_TYPE :: Packet_Type.TIME_SYNC;

    timestamp: float64;
}

Player_Input_Packet :: struct {
    PACKET_TYPE :: Packet_Type.PLAYER_INPUT;

    move_input:         Move_Input;
    cursor_position:    Vector2;

    main_attack:        bool;
    secondary_attack:   bool;
}

State_Packet :: struct {
    PACKET_TYPE :: Packet_Type.STATE;

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            print_to_builder(*sb, "_%1: [..] %1;\n", it);
        }
        return builder_to_string(*sb);
    }

    tick: Tick;
    timestamp: float64;
    is_delta: bool;
}

serialize_packet :: (data: *$Packet_Type) -> ByteBuffer {
    raw_data: ByteBuffer;
    raw_data.skip_note = "NoSync";
    set_allocator(*raw_data, context.allocator);

    packet_type := data.PACKET_TYPE;
    byte_buffer_write(*raw_data, *packet_type);
    byte_buffer_write(*raw_data, data);
    return raw_data;
}

decode_packet :: (packet: ByteBuffer, $type: Type) -> type {
    result: type;

    packet_type: Packet_Type = ---;
    byte_buffer_read(*packet, *packet_type);

    assert(packet_type == type.PACKET_TYPE);

    byte_buffer_read(*packet, *result);

    return result;
}

deserialize_packet :: (packet: *void) -> ByteBuffer {
    raw_data: ByteBuffer;
    //raw_data.skip_note = "NoSync";
    //set_allocator(*raw_data, context.allocator);

    //packet_data: [] u8;
    //packet_data.data = packet.data;
    //packet_data.count = packet.data_length;

    //array_copy(*raw_data.buff, packet_data);
    //raw_data.cursor = 0;
    return raw_data;
}
