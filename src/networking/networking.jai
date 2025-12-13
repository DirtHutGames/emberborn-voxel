SERVER_PORT :: 7891;
SERVER_ADDR :: "127.0.0.1";
MAX_CLIENTS :: 16;

g_is_server: bool = true;
g_is_client: bool = true;

networking_init :: () {
    if g_program_args_set.server {
        g_is_server = true;
        g_is_client = false;
    } else if g_program_args_set.client {
        g_is_server = false;
        g_is_client = true;
    }

    push_allocator(global_allocator);
    if g_is_server {
        net_init_server();
    }
    if g_is_client {
        net_init_client();
    }
}

networking_deinit :: () {
    push_allocator(global_allocator);
    if g_is_client {
        net_deinit_client();
    }
    if g_is_server {
        net_deinit_server();
    }
}

networking_pump_events :: () {
    if g_is_server {
        net_pump_server_events();
    }
    if g_is_client {
        net_pump_client_events();
    }
}

#load "client.jai";
#load "server.jai";
#load "packets.jai";
#load "snapshot.jai";
#load "interpolation.jai";

//enet :: #import "enet";
