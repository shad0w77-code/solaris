/**
 * @file src/solaris_net_helper.cpp
 * @brief Embedded UDP 48100 streaming network tester responder (PING/PONG + paced PCCD bursts).
 */

#include "solaris_net_helper.h"

#ifdef SOLARIS_NET_HELPER_STANDALONE
  #include <sstream>
  #define BOOST_LOG(lvl) if (true) {} else std::ostringstream()
#else
  #include "logging.h"
#endif

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <thread>
#include <vector>

#ifdef _WIN32
  #include <winsock2.h>
  #include <ws2tcpip.h>
#else
  #include <arpa/inet.h>
  #include <netinet/in.h>
  #include <sys/socket.h>
  #include <sys/time.h>
  #include <unistd.h>
#endif

namespace solaris::net_helper {

  namespace {

    std::atomic<bool> g_stop {false};
    std::atomic<bool> g_running {false};
    std::atomic<std::uint16_t> g_port {kDefaultPort};
    std::mutex g_lifecycle_mutex;
    std::jthread g_thread;

#ifdef _WIN32
    using socket_handle_t = SOCKET;
    constexpr socket_handle_t kInvalidSocket = INVALID_SOCKET;

    void close_socket(socket_handle_t sock) {
      if (sock != INVALID_SOCKET) {
        closesocket(sock);
      }
    }
#else
    using socket_handle_t = int;
    constexpr socket_handle_t kInvalidSocket = -1;

    void close_socket(socket_handle_t sock) {
      if (sock >= 0) {
        close(sock);
      }
    }
#endif

    inline void write_u32_le(std::uint8_t *dst, std::uint32_t value) {
      dst[0] = static_cast<std::uint8_t>(value & 0xffu);
      dst[1] = static_cast<std::uint8_t>((value >> 8u) & 0xffu);
      dst[2] = static_cast<std::uint8_t>((value >> 16u) & 0xffu);
      dst[3] = static_cast<std::uint8_t>((value >> 24u) & 0xffu);
    }

    void send_paced_burst(
      socket_handle_t sock,
      const sockaddr_in &peer,
      std::uint32_t id,
      std::uint32_t kbps,
      std::uint32_t duration_ms,
      std::uint32_t pkt_size
    ) {
      kbps = std::clamp<std::uint32_t>(kbps, 1000u, 500000u);
      duration_ms = std::clamp<std::uint32_t>(duration_ms, 500u, 10000u);
      pkt_size = std::clamp<std::uint32_t>(pkt_size, 64u, 1450u);

      const double bits_per_sec = static_cast<double>(kbps) * 1000.0;
      const double packets_per_sec = bits_per_sec / (static_cast<double>(pkt_size) * 8.0);
      const std::uint32_t total = std::max<std::uint32_t>(
        1u,
        static_cast<std::uint32_t>(packets_per_sec * (static_cast<double>(duration_ms) / 1000.0))
      );

      std::vector<std::uint8_t> pkt(pkt_size, 0u);
      pkt[0] = 'P';
      pkt[1] = 'C';
      pkt[2] = 'C';
      pkt[3] = 'D';
      write_u32_le(pkt.data() + 4, id);
      write_u32_le(pkt.data() + 12, total);

      const auto t_start = std::chrono::steady_clock::now();
      const double ns_per_pkt = 1e9 / packets_per_sec;

      for (std::uint32_t seq = 0; seq < total && !g_stop.load(std::memory_order_relaxed); ++seq) {
        const auto target = t_start + std::chrono::nanoseconds(static_cast<std::uint64_t>(seq * ns_per_pkt));
        while (!g_stop.load(std::memory_order_relaxed)) {
          const auto now = std::chrono::steady_clock::now();
          if (now >= target) {
            break;
          }
          const auto diff = target - now;
          if (diff > std::chrono::milliseconds(2)) {
            std::this_thread::sleep_for(diff - std::chrono::milliseconds(1));
          } else {
            std::this_thread::yield();
          }
        }
        write_u32_le(pkt.data() + 8, seq);
#ifdef _WIN32
        (void) sendto(
          sock,
          reinterpret_cast<const char *>(pkt.data()),
          static_cast<int>(pkt.size()),
          0,
          reinterpret_cast<const sockaddr *>(&peer),
          sizeof(peer)
        );
#else
        (void) sendto(
          sock,
          pkt.data(),
          pkt.size(),
          0,
          reinterpret_cast<const sockaddr *>(&peer),
          sizeof(peer)
        );
#endif
      }

      char done_msg[64];
      const int done_len = std::snprintf(done_msg, sizeof(done_msg), "DONE %u %u", id, total);
      if (done_len > 0) {
        for (int i = 0; i < 3; ++i) {
#ifdef _WIN32
          (void) sendto(
            sock,
            done_msg,
            done_len,
            0,
            reinterpret_cast<const sockaddr *>(&peer),
            sizeof(peer)
          );
#else
          (void) sendto(
            sock,
            done_msg,
            static_cast<std::size_t>(done_len),
            0,
            reinterpret_cast<const sockaddr *>(&peer),
            sizeof(peer)
          );
#endif
          std::this_thread::sleep_for(std::chrono::milliseconds(5));
        }
      }
    }

    void worker_loop(std::uint16_t port) {
#ifdef _WIN32
      WSADATA wsa_data {};
      const bool wsa_ok = WSAStartup(MAKEWORD(2, 2), &wsa_data) == 0;
      if (!wsa_ok) {
        BOOST_LOG(warning) << "solaris_net_helper: WSAStartup failed on UDP port " << port;
        g_running.store(false, std::memory_order_relaxed);
        return;
      }
#endif

      const socket_handle_t sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
      if (sock == kInvalidSocket) {
        BOOST_LOG(warning) << "solaris_net_helper: could not create UDP socket on port " << port;
#ifdef _WIN32
        WSACleanup();
#endif
        g_running.store(false, std::memory_order_relaxed);
        return;
      }

      const int reuse = 1;
      const int sndbuf = 4 * 1024 * 1024;
#ifdef _WIN32
      (void) setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, reinterpret_cast<const char *>(&reuse), sizeof(reuse));
      (void) setsockopt(sock, SOL_SOCKET, SO_SNDBUF, reinterpret_cast<const char *>(&sndbuf), sizeof(sndbuf));
      const DWORD rcv_timeout_ms = 250;
      (void) setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char *>(&rcv_timeout_ms), sizeof(rcv_timeout_ms));
#else
      (void) setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
      (void) setsockopt(sock, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));
      timeval tv {};
      tv.tv_usec = 250000;
      (void) setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
#endif

      sockaddr_in bind_addr {};
      bind_addr.sin_family = AF_INET;
      bind_addr.sin_addr.s_addr = htonl(INADDR_ANY);
      bind_addr.sin_port = htons(port);

      if (bind(sock, reinterpret_cast<const sockaddr *>(&bind_addr), sizeof(bind_addr)) != 0) {
        BOOST_LOG(warning) << "solaris_net_helper: failed to bind UDP port " << port;
        close_socket(sock);
#ifdef _WIN32
        WSACleanup();
#endif
        g_running.store(false, std::memory_order_relaxed);
        return;
      }

      g_port.store(port, std::memory_order_relaxed);
      g_running.store(true, std::memory_order_relaxed);
      BOOST_LOG(info) << "solaris_net_helper: listening on UDP port " << port << " for Eclipse network tests";

      char buf[512];
      while (!g_stop.load(std::memory_order_relaxed)) {
        sockaddr_in peer {};
#ifdef _WIN32
        int peer_len = sizeof(peer);
        const int n = recvfrom(sock, buf, static_cast<int>(sizeof(buf) - 1), 0, reinterpret_cast<sockaddr *>(&peer), &peer_len);
#else
        socklen_t peer_len = sizeof(peer);
        const ssize_t n = recvfrom(sock, buf, sizeof(buf) - 1, 0, reinterpret_cast<sockaddr *>(&peer), &peer_len);
#endif
        if (n <= 0) {
          continue;
        }
        buf[n] = '\0';

        if (std::strncmp(buf, "PING", 4) == 0) {
          char pong[64];
          unsigned seq = 0;
          const int plen = std::sscanf(buf + 4, " %u", &seq) == 1
                             ? std::snprintf(pong, sizeof(pong), "PONG %u", seq)
                             : std::snprintf(pong, sizeof(pong), "PONG");
          if (plen > 0) {
#ifdef _WIN32
            (void) sendto(sock, pong, plen, 0, reinterpret_cast<const sockaddr *>(&peer), peer_len);
#else
            (void) sendto(sock, pong, static_cast<std::size_t>(plen), 0, reinterpret_cast<const sockaddr *>(&peer), peer_len);
#endif
          }
          continue;
        }

        unsigned long id = 0;
        unsigned long kbps = 0;
        unsigned long duration_ms = 0;
        unsigned long pkt_size = 0;
        if (std::sscanf(buf, "TEST %lu %lu %lu %lu", &id, &kbps, &duration_ms, &pkt_size) == 4) {
          send_paced_burst(
            sock,
            peer,
            static_cast<std::uint32_t>(id),
            static_cast<std::uint32_t>(kbps),
            static_cast<std::uint32_t>(duration_ms),
            static_cast<std::uint32_t>(pkt_size)
          );
        }
      }

      g_running.store(false, std::memory_order_relaxed);
      close_socket(sock);
#ifdef _WIN32
      WSACleanup();
#endif
      BOOST_LOG(info) << "solaris_net_helper: stopped";
    }

  }  // namespace

  bool start(std::uint16_t port) {
    std::lock_guard lock(g_lifecycle_mutex);
    if (g_thread.joinable()) {
      return g_running.load(std::memory_order_relaxed);
    }
    g_stop.store(false, std::memory_order_relaxed);
    g_port.store(port, std::memory_order_relaxed);
    g_thread = std::jthread([port](std::stop_token) {
      worker_loop(port);
    });
    return true;
  }

  void stop() {
    std::lock_guard lock(g_lifecycle_mutex);
    g_stop.store(true, std::memory_order_relaxed);
    if (g_thread.joinable()) {
      g_thread.join();
    }
    g_running.store(false, std::memory_order_relaxed);
  }

  bool is_running() {
    return g_running.load(std::memory_order_relaxed);
  }

  std::uint16_t active_port() {
    return g_port.load(std::memory_order_relaxed);
  }

}  // namespace solaris::net_helper
