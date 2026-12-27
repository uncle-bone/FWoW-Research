import ctypes, struct, os
lib = ctypes.CDLL(os.path.expanduser("~/work/CascLib/build/libcasc.so"))
H = ctypes.c_void_p
lib.CascOpenStorage.argtypes = [ctypes.c_char_p, ctypes.c_uint32, ctypes.POINTER(H)]
lib.CascOpenStorage.restype = ctypes.c_bool
lib.CascOpenFile.argtypes = [H, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.POINTER(H)]
lib.CascOpenFile.restype = ctypes.c_bool
lib.CascGetFileSize.argtypes = [H, ctypes.POINTER(ctypes.c_uint32)]
lib.CascGetFileSize.restype = ctypes.c_uint32
lib.CascReadFile.argtypes = [H, ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)]
lib.CascReadFile.restype = ctypes.c_bool
lib.CascCloseFile.argtypes = [H]
lib.GetCascError.restype = ctypes.c_uint32
class Storage:
    def __init__(self, path, product):
        self.h = H()
        if not lib.CascOpenStorage((path + "*" + product).encode(), 0xFFFFFFFF, ctypes.byref(self.h)):
            raise RuntimeError("open storage failed, error %d" % lib.GetCascError())
    def read(self, fid):
        f = H()
        if not lib.CascOpenFile(self.h, ctypes.c_void_p(fid), 0xFFFFFFFF, 3, ctypes.byref(f)):
            return None
        size = lib.CascGetFileSize(f, None)
        buf = ctypes.create_string_buffer(size)
        got = ctypes.c_uint32()
        ok = lib.CascReadFile(f, buf, size, ctypes.byref(got))
        lib.CascCloseFile(f)
        return buf.raw[:got.value] if ok else None
def chunks(data):
    i = 0
    while i + 8 <= len(data):
        tag = data[i:i+4][::-1].decode("latin1"); n = struct.unpack_from("<I", data, i + 4)[0]
        yield tag, data[i + 8:i + 8 + n]
        i += 8 + n
TILE = 1600.0 / 3.0          # yards per ADT tile
CHUNK = TILE / 16.0          # yards per MCNK chunk
