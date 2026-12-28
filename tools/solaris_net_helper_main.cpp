#include "../src/solaris_net_helper.h"

#ifndef NOMINMAX
  #define NOMINMAX
#endif
#ifndef UNICODE
  #define UNICODE
#endif
#ifndef _UNICODE
  #define _UNICODE
#endif
#include <windows.h>
#include <shellapi.h>

#include <cstring>
#include <string>

namespace {

  constexpr UINT WM_TRAYICON = WM_APP + 1;
  constexpr UINT kTrayIconId = 1;
  constexpr UINT_PTR IDM_OPEN_UI = 1001;
  constexpr UINT_PTR IDM_UDP_STATUS = 1002;
  constexpr UINT_PTR IDM_EXIT = 1003;
  constexpr UINT_PTR IDM_RESTART_SVC = 1004;
  constexpr UINT_PTR IDM_TOGGLE_SVC = 1005;

  UINT g_wm_taskbar_created = 0;
  NOTIFYICONDATAW g_nid {};
  bool g_tray_added = false;
  HANDLE g_stop_event = nullptr;

  void open_solaris_webui() {
    ShellExecuteW(nullptr, L"open", L"https://localhost:47990/", nullptr, nullptr, SW_SHOWNORMAL);
  }

  const wchar_t *active_service_name() {
    SC_HANDLE scm = OpenSCManagerW(nullptr, nullptr, SC_MANAGER_CONNECT);
    if (!scm) return L"SolarisService";
    SC_HANDLE svc = OpenServiceW(scm, L"SolarisService", SERVICE_QUERY_STATUS);
    if (svc) {
      CloseServiceHandle(svc);
      CloseServiceHandle(scm);
      return L"SolarisService";
    }
    svc = OpenServiceW(scm, L"ApolloService", SERVICE_QUERY_STATUS);
    if (svc) {
      CloseServiceHandle(svc);
      CloseServiceHandle(scm);
      return L"ApolloService";
    }
    CloseServiceHandle(scm);
    return L"SolarisService";
  }

  bool is_solaris_service_running() {
    SC_HANDLE scm = OpenSCManagerW(nullptr, nullptr, SC_MANAGER_CONNECT);
    if (!scm) return false;
    SC_HANDLE svc = OpenServiceW(scm, active_service_name(), SERVICE_QUERY_STATUS);
    bool running = false;
    if (svc) {
      SERVICE_STATUS status {};
      if (QueryServiceStatus(svc, &status)) {
        running = status.dwCurrentState == SERVICE_RUNNING ||
                  status.dwCurrentState == SERVICE_START_PENDING;
      }
      CloseServiceHandle(svc);
    }
    CloseServiceHandle(scm);
    return running;
  }

  void run_service_action(const wchar_t *ps_cmd) {
    std::wstring args = L"-NoProfile -WindowStyle Hidden -Command \"";
    args += ps_cmd;
    args += L"\"";
    ShellExecuteW(nullptr, L"runas", L"powershell.exe", args.c_str(), nullptr, SW_HIDE);
  }

  HICON load_solaris_icon() {
    wchar_t exe_path[MAX_PATH] {};
    if (GetModuleFileNameW(nullptr, exe_path, MAX_PATH) > 0) {
      std::wstring dir(exe_path);
      const std::size_t slash = dir.find_last_of(L"\\/");
      if (slash != std::wstring::npos) {
        dir.resize(slash + 1);
        const std::wstring local_ico = dir + L"solaris.ico";
        HICON ico = static_cast<HICON>(
          LoadImageW(nullptr, local_ico.c_str(), IMAGE_ICON, 32, 32, LR_LOADFROMFILE)
        );
        if (ico) return ico;

        const std::wstring web_ico = dir + L"..\\assets\\web\\images\\solaris.ico";
        ico = static_cast<HICON>(
          LoadImageW(nullptr, web_ico.c_str(), IMAGE_ICON, 32, 32, LR_LOADFROMFILE)
        );
        if (ico) return ico;
      }
    }
    return LoadIconW(nullptr, IDI_APPLICATION);
  }

  void add_tray_icon(HWND hwnd, HICON icon) {
    ZeroMemory(&g_nid, sizeof(g_nid));
    g_nid.cbSize = sizeof(g_nid);
    g_nid.hWnd = hwnd;
    g_nid.uID = kTrayIconId;
    g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    g_nid.uCallbackMessage = WM_TRAYICON;
    g_nid.hIcon = icon;
    wcsncpy_s(g_nid.szTip, L"Solaris \u2014 Eclipse Host (UDP 48100)", _TRUNCATE);
    if (Shell_NotifyIconW(NIM_ADD, &g_nid)) {
      g_tray_added = true;
    }
  }

  void remove_tray_icon() {
    if (g_tray_added) {
      Shell_NotifyIconW(NIM_DELETE, &g_nid);
      g_tray_added = false;
    }
  }

  void show_context_menu(HWND hwnd) {
    HMENU menu = CreatePopupMenu();
    if (!menu) return;
    const bool svc_running = is_solaris_service_running();
    const bool udp_running = solaris::net_helper::is_running();

    std::wstring status_line = L"Servi\u00e7o: ";
    status_line += svc_running ? L"Ativo" : L"Parado";
    status_line += L" \u2022 UDP 48100: ";
    status_line += udp_running ? L"Ativo" : L"Inativo";

    AppendMenuW(menu, MF_STRING, IDM_OPEN_UI, L"Abrir Solaris (WebUI)");
    SetMenuDefaultItem(menu, IDM_OPEN_UI, FALSE);
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, IDM_RESTART_SVC, L"Reiniciar servi\u00e7o Solaris");
    AppendMenuW(
      menu,
      MF_STRING,
      IDM_TOGGLE_SVC,
      svc_running ? L"Parar servi\u00e7o Solaris" : L"Iniciar servi\u00e7o Solaris"
    );
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING | MF_GRAYED, IDM_UDP_STATUS, status_line.c_str());
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, IDM_EXIT, L"Sair do \u00edcone Solaris");

    POINT pt {};
    GetCursorPos(&pt);
    SetForegroundWindow(hwnd);
    TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN, pt.x, pt.y, 0, hwnd, nullptr);
    PostMessageW(hwnd, WM_NULL, 0, 0);
    DestroyMenu(menu);
  }

  LRESULT CALLBACK wnd_proc(HWND hwnd, UINT msg, WPARAM wparam, LPARAM lparam) {
    if (g_wm_taskbar_created != 0 && msg == g_wm_taskbar_created) {
      if (g_nid.hIcon) {
        add_tray_icon(hwnd, g_nid.hIcon);
      }
      return 0;
    }

    switch (msg) {
      case WM_TRAYICON:
        switch (LOWORD(lparam)) {
          case WM_LBUTTONDBLCLK:
            open_solaris_webui();
            break;
          case WM_RBUTTONUP:
          case WM_CONTEXTMENU:
            show_context_menu(hwnd);
            break;
          default:
            break;
        }
        return 0;

      case WM_COMMAND:
        switch (LOWORD(wparam)) {
          case IDM_OPEN_UI:
            open_solaris_webui();
            break;
          case IDM_RESTART_SVC: {
            std::wstring cmd = L"Restart-Service -Name '";
            cmd += active_service_name();
            cmd += L"' -Force";
            run_service_action(cmd.c_str());
            break;
          }
          case IDM_TOGGLE_SVC: {
            std::wstring cmd = is_solaris_service_running() ? L"Stop-Service -Name '" : L"Start-Service -Name '";
            cmd += active_service_name();
            cmd += is_solaris_service_running() ? L"' -Force" : L"'";
            run_service_action(cmd.c_str());
            break;
          }
          case IDM_EXIT:
            PostQuitMessage(0);
            break;
          default:
            break;
        }
        return 0;

      case WM_DESTROY:
        remove_tray_icon();
        PostQuitMessage(0);
        return 0;

      default:
        return DefWindowProcW(hwnd, msg, wparam, lparam);
    }
  }

}  // namespace

int WINAPI WinMain(HINSTANCE instance, HINSTANCE, LPSTR, int) {
  HANDLE single_mutex = CreateMutexW(nullptr, TRUE, L"Local\\SolarisNetHelperMutex");
  if (single_mutex && GetLastError() == ERROR_ALREADY_EXISTS) {
    CloseHandle(single_mutex);
    return 0;
  }

  g_stop_event = CreateEventW(nullptr, TRUE, FALSE, L"Local\\SolarisNetHelperStop");
  g_wm_taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");

  HICON icon = load_solaris_icon();
  WNDCLASSW wc {};
  wc.lpfnWndProc = wnd_proc;
  wc.hInstance = instance;
  wc.lpszClassName = L"SolarisTrayHelperWindow";
  wc.hIcon = icon;
  RegisterClassW(&wc);

  HWND hwnd = CreateWindowExW(
    0,
    wc.lpszClassName,
    L"Solaris",
    0,
    0,
    0,
    0,
    0,
    nullptr,
    nullptr,
    instance,
    nullptr
  );

  if (hwnd) {
    add_tray_icon(hwnd, icon);
  }

  solaris::net_helper::start(solaris::net_helper::kDefaultPort);

  MSG msg {};
  bool running = true;
  while (running) {
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      if (msg.message == WM_QUIT) {
        running = false;
        break;
      }
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }
    if (!running) break;

    if (g_stop_event) {
      const DWORD wait_rc = MsgWaitForMultipleObjects(1, &g_stop_event, FALSE, INFINITE, QS_ALLINPUT);
      if (wait_rc == WAIT_OBJECT_0) {
        running = false;
      }
    } else {
      WaitMessage();
    }
  }

  solaris::net_helper::stop();
  remove_tray_icon();
  if (hwnd) DestroyWindow(hwnd);
  if (g_stop_event) CloseHandle(g_stop_event);
  if (single_mutex) {
    ReleaseMutex(single_mutex);
    CloseHandle(single_mutex);
  }
  return 0;
}
