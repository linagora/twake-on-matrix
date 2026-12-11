// The prebuilt Firebase C++ SDK that firebase_core downloads is compiled with
// the STL of Visual Studio 2022 17.14 (MSVC 14.44), whose std::string calls a
// vectorized helper that older STLs do not ship. Linking it with an older
// toolset fails with:
//   error LNK2019: unresolved external symbol
//   __std_find_first_of_trivial_pos_1
// This file provides that helper with the same contract as the STL one, only
// for the toolsets that lack it: a newer toolset uses its own.
#include <cstddef>

#if defined(_MSC_VER) && _MSC_VER < 1944

extern "C" __declspec(noalias) size_t __stdcall
__std_find_first_of_trivial_pos_1(const void* const haystack,
                                  const size_t haystack_length,
                                  const void* const needle,
                                  const size_t needle_length) noexcept {
  const auto* const hay = static_cast<const unsigned char*>(haystack);
  const auto* const set = static_cast<const unsigned char*>(needle);
  for (size_t i = 0; i < haystack_length; ++i) {
    for (size_t j = 0; j < needle_length; ++j) {
      if (hay[i] == set[j]) {
        return i;
      }
    }
  }
  // Not found: the STL returns size_t(-1), and its callers map it to npos.
  return static_cast<size_t>(-1);
}

#endif
