SERVER_PORT :: 7891;
SERVER_ADDR :: "127.0.0.1";

init_networking_server :: () {
    enet.initialize() {
        log_error("Failed to initialize enet");
        return;
    }

    log("Running as SERVER");
    address: enet.Address;
    address.host = enet.HOST_ANY;l
    address.port = SERVER_PORT;

    host, succes
}


deinit_networking :: () {
    enet.deinitialize();
}

enet :: #import "enet";
