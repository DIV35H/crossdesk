/*
 * VendiDesk addition (not part of upstream CrossDesk). GPL-3.0-only.
 */

#include "vendidesk_managed.h"

#include <atomic>
#include <cctype>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <sstream>
#include <string_view>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <sddl.h>
#include <shlobj.h>
#else
#include <unistd.h>
#endif

namespace crossdesk::vendidesk {
namespace {

constexpr std::string_view kAlphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";

std::atomic<int> managed_state{-1};  // -1: not read yet, 0: no, 1: yes
std::atomic<bool> managed_changed{false};
std::mutex file_mutex;

#ifdef _WIN32
std::filesystem::path DataDirectory() {
  PWSTR raw = nullptr;
  std::filesystem::path base;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_ProgramData, 0, nullptr, &raw)) && raw) base = raw;
  if (raw) CoTaskMemFree(raw);
  return base.empty() ? base : base / L"VendiDesk";
}

// Creates %ProgramData%\VendiDesk: administrators and SYSTEM full control,
// users read only. Works only in an elevated or SYSTEM process.
bool EnsureDataDirectory(const std::filesystem::path& directory) {
  if (directory.empty()) return false;
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
          L"D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;FR;;;BU)", SDDL_REVISION_1, &descriptor,
          nullptr))
    return false;
  SECURITY_ATTRIBUTES attributes{sizeof(attributes), descriptor, FALSE};
  const BOOL created = CreateDirectoryW(directory.c_str(), &attributes);
  const DWORD error = created ? ERROR_SUCCESS : GetLastError();
  LocalFree(descriptor);
  return created || error == ERROR_ALREADY_EXISTS;
}

// Writes a small file readable only by administrators and SYSTEM (or, with
// `users_may_read`, also by users). Replaces an existing file.
bool WriteProtectedFile(const std::filesystem::path& path, const std::string& text,
                        bool users_may_read) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  const wchar_t* sddl = users_may_read ? L"D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;FR;;;BU)"
                                       : L"D:P(A;;FA;;;SY)(A;;FA;;;BA)";
  if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl, SDDL_REVISION_1, &descriptor, nullptr))
    return false;
  SECURITY_ATTRIBUTES attributes{sizeof(attributes), descriptor, FALSE};
  DeleteFileW(path.c_str());  // CREATE_ALWAYS keeps an existing file's permissions
  HANDLE file = CreateFileW(path.c_str(), GENERIC_WRITE, 0, &attributes, CREATE_NEW,
                            FILE_ATTRIBUTE_NORMAL, nullptr);
  LocalFree(descriptor);
  if (file == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  const BOOL ok = WriteFile(file, text.data(), static_cast<DWORD>(text.size()), &written, nullptr) &&
                  written == text.size() && FlushFileBuffers(file);
  CloseHandle(file);
  if (!ok) DeleteFileW(path.c_str());
  return ok;
}

std::optional<std::string> ReadSmallFile(const std::filesystem::path& path) {
  std::ifstream in(path, std::ios::binary);
  if (!in) return std::nullopt;
  std::string text(256, '\0');
  in.read(text.data(), static_cast<std::streamsize>(text.size()));
  text.resize(static_cast<size_t>(in.gcount()));
  return text;
}
#endif

}  // namespace

std::string NormalizeEnrolCode(const std::string& text) {
  if (text.size() > 32) return {};
  std::string code;
  for (char c : text) {
    if (c == '-' || c == ' ') continue;
    c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
    if (kAlphabet.find(c) == std::string_view::npos) return {};
    code += c;
  }
  return code.size() == 12 ? code : std::string();
}

bool SavePendingEnrolCode(const std::string& text, std::string& error) {
  const auto code = NormalizeEnrolCode(text);
  if (code.empty()) {
    error = "That is not an enrolment code. Codes look like K7Q2-M9XD-4HTR.";
    return false;
  }
#ifdef _WIN32
  std::lock_guard<std::mutex> lock(file_mutex);
  const auto directory = DataDirectory();
  if (!EnsureDataDirectory(directory) ||
      !WriteProtectedFile(directory / L"enrol-code", code, false)) {
    error = "Could not store the code. Run this from an administrator terminal.";
    return false;
  }
  return true;
#else
  error = "Enrolment codes are supported on Windows only.";
  return false;
#endif
}

std::optional<std::string> PendingEnrolCode() {
#ifdef _WIN32
  std::lock_guard<std::mutex> lock(file_mutex);
  const auto text = ReadSmallFile(DataDirectory() / L"enrol-code");
  if (!text) return std::nullopt;
  auto code = NormalizeEnrolCode(*text);
  if (code.empty()) return std::nullopt;
  return code;
#else
  return std::nullopt;
#endif
}

void ClearPendingEnrolCode() {
#ifdef _WIN32
  std::lock_guard<std::mutex> lock(file_mutex);
  DeleteFileW((DataDirectory() / L"enrol-code").c_str());
#endif
}

bool IsManaged() {
  int state = managed_state.load();
  if (state < 0) {
    int read = 0;
#ifdef _WIN32
    {
      std::lock_guard<std::mutex> lock(file_mutex);
      const auto text = ReadSmallFile(DataDirectory() / L"managed");
      read = text && text->rfind("1", 0) == 0 ? 1 : 0;
    }
#endif
    int expected = -1;
    managed_state.compare_exchange_strong(expected, read);
    state = managed_state.load();
  }
  return state == 1;
}

void SetManaged(bool managed) {
  const bool before = IsManaged();
  managed_state.store(managed ? 1 : 0);
  if (before != managed) managed_changed.store(true);
#ifdef _WIN32
  // Only an administrator or SYSTEM process (the machine host) can write
  // here; a user's process keeps the state in memory.
  std::lock_guard<std::mutex> lock(file_mutex);
  const auto directory = DataDirectory();
  if (managed) {
    const auto current = ReadSmallFile(directory / L"managed");
    if ((!current || current->rfind("1", 0) != 0) && EnsureDataDirectory(directory))
      WriteProtectedFile(directory / L"managed", "1", true);
  } else {
    DeleteFileW((directory / L"managed").c_str());
  }
#endif
}

bool ConsumeManagedChange() { return managed_changed.exchange(false); }

std::string ComputerName() {
#ifdef _WIN32
  wchar_t buffer[MAX_COMPUTERNAME_LENGTH + 1] = {};
  DWORD size = MAX_COMPUTERNAME_LENGTH + 1;
  if (!GetComputerNameW(buffer, &size)) return {};
  const int bytes = WideCharToMultiByte(CP_UTF8, 0, buffer, static_cast<int>(size), nullptr, 0, nullptr, nullptr);
  std::string name(bytes > 0 ? bytes : 0, '\0');
  if (bytes > 0)
    WideCharToMultiByte(CP_UTF8, 0, buffer, static_cast<int>(size), name.data(), bytes, nullptr, nullptr);
  return name;
#else
  char buffer[256] = {};
  if (gethostname(buffer, sizeof(buffer) - 1) != 0) return {};
  return buffer;
#endif
}

bool OutgoingConnectionsAllowed() { return false; }

}  // namespace crossdesk::vendidesk
