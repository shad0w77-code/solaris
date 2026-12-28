/**
 * @file src/solaris_net_helper.h
 * @brief Embedded UDP 48100 streaming network tester responder for Eclipse clients.
 */
#pragma once

#include <cstdint>

namespace solaris::net_helper {

  constexpr std::uint16_t kDefaultPort = 48100u;

  bool start(std::uint16_t port = kDefaultPort);
  void stop();
  bool is_running();
  std::uint16_t active_port();

}  // namespace solaris::net_helper
