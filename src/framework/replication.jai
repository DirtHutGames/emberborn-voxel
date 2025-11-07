Replication_Flags :: enum_flags {
    NONE                    :: 0;
    REPLICATE_TO_CLIENT     :: 1 << 0;
    REPLICATED              :: 1 << 1;
}

Replication_Info :: struct {
    flags: Replication_Flags; @NoSync
    // which peer is this entity controlled by
    controlled_by: u32;
}
