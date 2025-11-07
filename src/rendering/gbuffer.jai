GBuffer :: struct {
    extent: Extent2D;

    arena: *Arena;

    albedo, prev_albedo: *RHIImage;
    irradiance, prev_irradiance: *RHIImage;
    depth, prev_depth: *RHIImage;
    moments, prev_moments: *RHIImage;
    history_len: *RHIImage;

    albedo_state, prev_albedo_state: RDGResourceStateData;
    irradiance_state, prev_irradiance_state: RDGResourceStateData;
    depth_state, prev_depth_state: RDGResourceStateData;
    moments_state, prev_moments_state: RDGResourceStateData;
    history_len_state: RDGResourceStateData;

    needs_clear: bool;
}

RDG_GBuffer :: struct {
    extent: Extent2D;

    albedo, prev_albedo: RDGResourceViewHandle;
    irradiance, prev_irradiance: RDGResourceViewHandle;
    depth, prev_depth: RDGResourceViewHandle;
    moments, prev_moments: RDGResourceViewHandle;
    history_len: RDGResourceViewHandle;
}

init :: (gbuffer: *GBuffer, extent: Extent2D) {
    if gbuffer.arena == null {
        gbuffer.arena = make_arena();
    }

    gbuffer.extent = extent;

    albedo_info := RHIImageCreateInfo.{
        extent = extent,
        format = .R8G8B8A8_UNORM,
        usage_flags = .TEXTURE_BIT | .RW_TEXTURE_BIT | .TRANSFER_DST_BIT
    };

    gbuffer.albedo = rhi_image_create(albedo_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);
    gbuffer.prev_albedo = rhi_image_create(albedo_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);

    irradiance_info := RHIImageCreateInfo.{
        extent = extent,
        format = .R16G16B16A16_SFLOAT,
        usage_flags = .TEXTURE_BIT | .RW_TEXTURE_BIT | .TRANSFER_DST_BIT
    };

    gbuffer.irradiance = rhi_image_create(irradiance_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);
    gbuffer.prev_irradiance = rhi_image_create(irradiance_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);

    depth_info := RHIImageCreateInfo.{
        extent = extent,
        format = .R32_SFLOAT,
        usage_flags = .TEXTURE_BIT | .RW_TEXTURE_BIT | .TRANSFER_DST_BIT,
    };

    gbuffer.depth = rhi_image_create(depth_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);
    gbuffer.prev_depth = rhi_image_create(depth_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);

    moments_info := RHIImageCreateInfo.{
        extent = extent,
        format = .R16G16_SFLOAT,
        usage_flags = .TEXTURE_BIT | .RW_TEXTURE_BIT | .TRANSFER_DST_BIT,
    };

    gbuffer.moments = rhi_image_create(moments_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);
    gbuffer.prev_moments = rhi_image_create(moments_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);

    history_info := RHIImageCreateInfo.{
        extent = extent,
        format = .R8_UINT,
        usage_flags = .TEXTURE_BIT | .RW_TEXTURE_BIT | .TRANSFER_DST_BIT,
    };

    gbuffer.history_len = rhi_image_create(history_info, .DEVICE_LOCAL_BIT, 0, false, gbuffer.arena);

    gbuffer.needs_clear = true;
}

reset :: (gbuffer: *GBuffer) {
    if gbuffer.arena {
        rhi_image_destroy(gbuffer.albedo);
        rhi_image_destroy(gbuffer.prev_albedo);
        rhi_image_destroy(gbuffer.irradiance);
        rhi_image_destroy(gbuffer.prev_irradiance);
        rhi_image_destroy(gbuffer.depth);
        rhi_image_destroy(gbuffer.prev_depth);
        rhi_image_destroy(gbuffer.moments);
        rhi_image_destroy(gbuffer.prev_moments);
        rhi_image_destroy(gbuffer.history_len);


        gbuffer.albedo_state = .{};
        gbuffer.prev_albedo_state = .{};
        gbuffer.irradiance_state = .{};
        gbuffer.prev_irradiance_state = .{};
        gbuffer.depth_state = .{};
        gbuffer.prev_depth_state = .{};
        gbuffer.moments_state = .{};
        gbuffer.prev_moments_state = .{};

        reset(gbuffer.arena);

        g_num_steady_frames = 0;
    }
}

flip :: (gbuffer: *GBuffer) {
    gbuffer.albedo, gbuffer.prev_albedo = gbuffer.prev_albedo, gbuffer.albedo;
    gbuffer.irradiance, gbuffer.prev_irradiance = gbuffer.prev_irradiance, gbuffer.irradiance;
    gbuffer.depth, gbuffer.prev_depth = gbuffer.prev_depth, gbuffer.depth;
    gbuffer.moments, gbuffer.prev_moments = gbuffer.prev_moments, gbuffer.moments;

    gbuffer.albedo_state, gbuffer.prev_albedo_state = gbuffer.prev_albedo_state, gbuffer.albedo_state;
    gbuffer.irradiance_state, gbuffer.prev_irradiance_state = gbuffer.prev_irradiance_state, gbuffer.irradiance_state;
    gbuffer.depth_state, gbuffer.prev_depth_state = gbuffer.prev_depth_state, gbuffer.depth_state;
    gbuffer.moments_state, gbuffer.prev_moments_state = gbuffer.prev_moments_state, gbuffer.moments_state;
}

clear :: (rg: *RenderGraph, gbuffer: RDG_GBuffer) {
    add_clear_image_pass(rg, gbuffer.albedo, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.prev_albedo, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.irradiance, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.prev_irradiance, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.depth, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.prev_depth, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.moments, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.prev_moments, .{.[0, 0, 0, 0]});
    add_clear_image_pass(rg, gbuffer.history_len, .{.[0, 0, 0, 0]});
}

rdg_import :: (rg: *RenderGraph, gbuffer: GBuffer) -> RDG_GBuffer {
    result: RDG_GBuffer;
    result.extent = gbuffer.extent;

    result.albedo           = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.albedo, "Albedo", *gbuffer.albedo_state), "Albedo View");
    result.prev_albedo      = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.prev_albedo, "Previous Albedo", *gbuffer.prev_albedo_state), "Previous Albedo View");
    result.irradiance       = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.irradiance, "Irradiance", *gbuffer.irradiance_state), "Irradiance View");
    result.prev_irradiance  = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.prev_irradiance, "Previous Irradiance", *gbuffer.prev_irradiance_state), "Previous Irradiance View");
    result.depth            = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.depth, "Depth", *gbuffer.depth_state), "Depth View");
    result.prev_depth       = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.prev_depth, "Previous Depth", *gbuffer.prev_depth_state), "Previous Depth View");
    result.moments          = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.moments, "Moments", *gbuffer.moments_state), "Moments View");
    result.prev_moments     = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.prev_moments, "Previous Moments", *gbuffer.prev_moments_state), "Previous Moments View");
    result.history_len      = rdg_create_image_view(rg, rdg_import_image(rg, gbuffer.history_len, "History Len", *gbuffer.history_len_state), "History Len View");

    return result;
}
