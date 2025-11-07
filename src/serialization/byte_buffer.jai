#scope_export

// #todo: ByteBufferView struct would be very useful
ByteBuffer :: struct {
    buff: [..] u8;
    cursor: s64;

    // if only-note is set, it will only serialize members with the note
    only_note: string;
    // if skip note is set, it will skip serializing members that have that note (besides @NoSerialize which will always be skipped)
    skip_note: string;
}

copy :: (buffer: *ByteBuffer) -> ByteBuffer {
    result: ByteBuffer;

    array_copy(*result.buff, buffer.buff);
    result.only_note = buffer.only_note;
    result.skip_note = buffer.skip_note;

    return result;
}

set_allocator :: (buff: *ByteBuffer, allocator: Allocator) {
    buff.buff.allocator = allocator;
}

byte_buffer_write :: (out_buffer: *ByteBuffer, data: *$Type, ignore_notes := false) {
    byte_buffer_write(out_buffer, data, type_info(Type), ignore_notes);
} @NoProfile

byte_buffer_write :: (out_buffer: *ByteBuffer, data: *void, info: *Type_Info, ignore_notes := false) {
    if info.type == {
        // handle primitive types the same way:
        case .BOOL; #through ;
        case .INTEGER; #through;
        case .FLOAT; #through;
        case .ENUM;
            write_value(out_buffer, data, info.runtime_size);
        case .STRING;
            str := cast(*string) data;
            byte_buffer_write(out_buffer, *str.count, ignore_notes);
            for 0..str.count-1 {
                byte_buffer_write(out_buffer, *str.data[it], ignore_notes);
            }
        case .ARRAY;
            array_info := cast(*Type_Info_Array) info;

            // resizable arrays/arrays views have the same layout in memory so we can cast the data pointer to an array to grab the count member:
            array_count: s64 = array_info.array_count;
            if array_count == -1 {
                array_count = (cast(*[] int) data).count;
            }
            assert(array_count != -1);

            byte_buffer_write(out_buffer, *array_count, type_info(s64), ignore_notes);

            array_data: *void = ifx array_info.array_type == .RESIZABLE {
                (cast(*[] int) data).data;
            } else {
                (cast(*[1] int) data).data;
            };

            for 0..array_count-1 {
                byte_buffer_write(out_buffer, array_data, array_info.element_type, ignore_notes);
                array_data += array_info.element_type.runtime_size;
            }
        case .STRUCT;
            struct_info := cast(*Type_Info_Struct) info;
            write_struct_members(out_buffer, data, struct_info.members, ignore_notes);
        case .VARIANT;
            variant_info := info.(*Type_Info_Variant).variant_of;
            byte_buffer_write(out_buffer, data, variant_info, ignore_notes);
        case .POINTER;
            assert(false, "Pointer serialization is forbidden");
        case;
            assert(false, "Unsupported type");
    }
} @NoProfile

byte_buffer_read :: (buffer: *ByteBuffer, data: *$Type, ignore_notes := false) {
    byte_buffer_read(buffer, data, type_info(Type), ignore_notes);
} @NoProfile

byte_buffer_read :: (buffer: *ByteBuffer, data_out: *void, info: *Type_Info, ignore_notes := false) {
    if info.type == {
        // handle primitive types the same way:
        case .BOOL; #through ;
        case .INTEGER; #through;
        case .FLOAT; #through;
        case .ENUM;
            read_value(buffer, data_out, info.runtime_size);
        case .STRING;
            // #todo: should be the same as arrays
            str := cast(*string) data_out;
            sb: String_Builder;
            str_count: s64;
            byte_buffer_read(buffer, *str_count, ignore_notes);
            for 0..str_count-1 {
                byte: u8;
                byte_buffer_read(buffer, *byte, ignore_notes);
                append(*sb, byte);
            }
            {
                << str = builder_to_string(*sb);
            }
    case .ARRAY;
            array_info := cast(*Type_Info_Array) info;

            array_count: s64;
            byte_buffer_read(buffer, *array_count, type_info(s64), ignore_notes);
            
            // otherwise, use the data pointer already stored there
			array_data := data_out;

			if array_info.array_type == .RESIZABLE {
                // if the array is a dynamic array, we need to alloc a memory block for it
                result := cast(*[..] u8) data_out;
                {
                    result.data = realloc(result.data, array_count * array_info.element_type.runtime_size, 0,, allocator = result.allocator);
                    memset(result.data, 0, array_count * array_info.element_type.runtime_size);
                    result.allocator = context.allocator;
                }
                result.count = array_count;
                result.allocated = array_count;
				
                array_data = result.data;
            } else {
                // if the type is non-resizable, we can add validation to ensure the serialized count matches
                assert(array_info.array_count == array_count);
            }

            for 0..array_count-1 {
                byte_buffer_read(buffer, array_data, array_info.element_type, ignore_notes);
                array_data += array_info.element_type.runtime_size;
            }
        case .STRUCT;
            struct_info := cast(*Type_Info_Struct) info;
            read_struct_members(buffer, data_out, struct_info.members, ignore_notes);
        case .VARIANT;
            variant_info := info.(*Type_Info_Variant).variant_of;
            byte_buffer_read(buffer, data_out, variant_info, ignore_notes);
        case .POINTER;
            assert(false, "Pointer serialization is forbidden");
        case;
            assert(false, "Unsupported type");
    }
} @NoProfile

free :: (byte_buff: *ByteBuffer) {
    array_reset(*byte_buff.buff);
    byte_buff.cursor = 0;
}

copy_to_buffer :: (buffer: *ByteBuffer, data: [] u8) {
    array_copy(*buffer.buff, data);
    buffer.cursor = data.count;
}


#scope_file

BasicEnum :: enum u8 {
    Foo;
    Bar;
}

write_struct_members :: (out_buffer: *ByteBuffer, data: *void, members: [] Type_Info_Struct_Member, ignore_notes := false) {
    // we need to store the last offset because #place will place members at weird locations and we want to ignore members
    last_offset := 0;
    for * member : members {
        if member.offset_in_bytes < last_offset then continue;
        last_offset = member.offset_in_bytes;

        if member.flags & .CONSTANT then continue;
        if !ignore_notes {
            if out_buffer.only_note.count > 0 && !has_note(member, out_buffer.only_note) then continue;
            if out_buffer.skip_note.count > 0 && has_note(member, out_buffer.skip_note) then continue;
        }

        for note : member.notes {
            if note == "NoSerialize" then continue member;
        }

        byte_buffer_write(out_buffer, data + member.offset_in_bytes, member.type, ignore_notes = true);
    }
} @NoProfile

read_struct_members :: (buffer: *ByteBuffer, data_out: *void, members: [] Type_Info_Struct_Member, ignore_notes := false) {
    last_offset := 0;
    for * member : members {
        if member.offset_in_bytes < last_offset then continue;
        last_offset = member.offset_in_bytes;

        if member.flags & .CONSTANT then continue;
        if !ignore_notes {
            if buffer.only_note.count > 0 && !has_note(member, buffer.only_note) then continue;
            if buffer.skip_note.count > 0 && has_note(member, buffer.skip_note) then continue;
        }

        for note : member.notes {
            if note == "NoSerialize" then continue member;
        }
        
        byte_buffer_read(buffer, data_out + member.offset_in_bytes, member.type, ignore_notes = true);
    }
} @NoProfile

/** Appends data with a big endian byte ordering */
write_value :: (using out_buffer: *ByteBuffer, data: *u8, size: s64) {
    if big_endian() {
        for 0..size-1 {
            array_add(*buff, data[it]);
        }
    }
    else {
        for #v2 < 0..size-1 {
            array_add(*buff, data[it]);
        }
    }

    out_buffer.cursor += size;
} @NoProfile
read_value :: (using buffer: *ByteBuffer, out_data: *u8, size: s64) {
    if big_endian() {
        for 0..size-1 {
            out_data[it] = buff[buffer.cursor + it];
        }
    }
    else {
        for 0..size-1 {
            out_data[(size - 1) - it] = buff[buffer.cursor + it];
        }
    }
    cursor += size;
} @NoProfile

/** Quick and dirty test to see what byte order this machine is on.
    This is really stupid.. surely the language can tell me..
 */
big_endian :: () -> bool {
    x : s16 = 1;

    b : *u8 = cast(*u8) *x;

    if b[0] return false;
    return true;
}

#import "String";
