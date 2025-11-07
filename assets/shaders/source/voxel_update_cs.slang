
import "common";
import "voxel_volume";

struct SectorUpdateRecord {
    uint sector_index;
    SectorInfo alloc_info;
    uint64_t alloc_mask;
    uint64_t dirty_mask;
    uint8_t* source_data;
};

struct PushConsts {
    uint num_records;
    SectorUpdateRecord* records;

    Voxel_Volume volume;
};

[vk::push_constant] PushConsts g_push_consts;

void generate_voxel_masks(uint8_t* source, uint64_t* dest) {
    for (uint cy = 0; cy < BRICK_SIZE; cy += 4)
    for (uint cz = 0; cz < BRICK_SIZE; cz += 4)
    for (uint cx = 0; cx < BRICK_SIZE; cx += 4) {
        uint mask1 = 0, mask2 = 0;

        for (uint vz = 0; vz < 2; vz++)
        for (uint vy = 0; vy < 4; vy++)
        for (uint vx = 0; vx < 4; vx++) {
            bool occupied1 = source[get_linear_index(uint3(cx + vx, cy + vy, cz + vz + 0), BRICK_SIZE, BRICK_SIZE)] != 0;
            mask1 |= uint(occupied1) << (vx + vy * 4 + vz * 16);

            bool occupied2 = source[get_linear_index(uint3(cx + vx, cy + vy, cz + vz + 2), BRICK_SIZE, BRICK_SIZE)] != 0;
            mask2 |= uint(occupied2) << (vx + vy * 4 + vz * 16);
        }
        uint cellOffset = get_linear_index(uint3(cx, cy, cz) / 4u, BRICK_SIZE / 4, BRICK_SIZE / 4);
        dest[cellOffset] = mask1 | uint64_t(mask2) << 32;
    }
}


[numthreads(64)]
void main(uint index: SV_DispatchThreadID) {
    if (index >= g_push_consts.num_records) return;

    SectorUpdateRecord record = g_push_consts.records[index];
    Voxel_Storage* storage = g_push_consts.volume.storage;
    storage->alloc_masks[record.sector_index] = record.alloc_mask;
    storage->sectors[record.sector_index] = record.alloc_info;

    uint3 sector_pos = get_pos_from_linear_index(record.sector_index, NUM_SECTORS_H, NUM_SECTORS_V);

    uint64_t* sector_mask = &storage->sector_masks[get_linear_index(sector_pos / 4, NUM_SECTORS_H / 4, NUM_SECTORS_V / 4)];
    InterlockedSetBit(*sector_mask, get_linear_index(sector_pos, 4, 4), record.alloc_mask != 0);

    uint8_t* storage_data = &g_push_consts.volume.storage->brick_voxel_data[record.alloc_info.base_address()];
    uint num_pages = (popcount64(record.alloc_mask) * record.alloc_info.brick_stride()) / 16u;
    for (uint i = 0; i < num_pages; ++i) {
        ((uint64_t2*)storage_data)[i] = ((uint64_t2*)record.source_data)[i];
    }

    uint alloc_index = 0;
    for (uint64_t mask = record.alloc_mask; mask != 0; mask &= mask - 1) {
        uint brick_index = tzcnt64(mask);
        generate_voxel_masks(&storage_data[alloc_index * record.alloc_info.brick_stride()], &g_push_consts.volume.occupancy[record.alloc_info.base_address() / 64 + alloc_index * OCC_STRIDE]);
        alloc_index++;
    }
}
