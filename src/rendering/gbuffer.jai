GBuffer :: struct {
    extent: Vector2u;

    albedo, prev_albedo: Gpu_Texture;
    irradiance, prev_irradiance: Gpu_Texture;
    depth, prev_depth: Gpu_Texture;

    albedo_view, prev_albedo_view: Gpu_Texture_View;
    irradiance_view, prev_irradiance_view: Gpu_Texture_View;
    depth_view, prev_depth_view: Gpu_Texture_View;
}

init :: (gbuffer: *GBuffer, extent: Vector2u) {
    gbuffer.extent = extent;

    albedo_desc := Gpu_Texture_Desc.{
        dimensions = .[extent.x, extent.y, 1],
        format = .R8G8B8A8_UNORM,
        usage = .SAMPLED | .STORAGE | .TRANSFER_DST
    };

    _, gbuffer.albedo = gpu_create_texture(albedo_desc);
    gbuffer.albedo_view = gpu_texture_view(gbuffer.albedo);

    irradiance_desc := Gpu_Texture_Desc.{
        dimensions = .[extent.x, extent.y, 1],
        format = .R16G16B16A16_SFLOAT,
        usage = .SAMPLED | .STORAGE | .TRANSFER_DST
    };

    _, gbuffer.irradiance = gpu_create_texture(irradiance_desc);
    gbuffer.irradiance_view = gpu_texture_view(gbuffer.irradiance);

    depth_desc := Gpu_Texture_Desc.{
        dimensions = .[extent.x, extent.y, 1],
        format = .R32_SFLOAT,
        usage = .SAMPLED | .STORAGE | .TRANSFER_DST
    };

    _, gbuffer.depth = gpu_create_texture(depth_desc);
    gbuffer.depth_view = gpu_texture_view(gbuffer.depth);
}

reset :: (gbuffer: *GBuffer) {
    gpu_free(gbuffer.albedo);
    gpu_free(gbuffer.prev_albedo);
    gpu_free(gbuffer.irradiance);
    gpu_free(gbuffer.prev_irradiance);
    gpu_free(gbuffer.depth);
    gpu_free(gbuffer.prev_depth);
}

clear :: (cmd_buff: Gpu_Command_Buffer, gbuffer: GBuffer) {
    gpu_clear_texture(cmd_buff, gbuffer.albedo, .{_float = .[0, 0, 0, 0]});
    gpu_clear_texture(cmd_buff, gbuffer.prev_albedo, .{_float = .[0, 0, 0, 0]});
    gpu_clear_texture(cmd_buff, gbuffer.irradiance, .{_float = .[0, 0, 0, 0]});
    gpu_clear_texture(cmd_buff, gbuffer.prev_irradiance, .{_float = .[0, 0, 0, 0]});
    gpu_clear_texture(cmd_buff, gbuffer.depth, .{_float = .[0, 0, 0, 0]});
    gpu_clear_texture(cmd_buff, gbuffer.prev_depth, .{_float = .[0, 0, 0, 0]});
}
