#!/usr/bin/env python3
"""Поднять окно GTKWave наверх (X11, без wmctrl/xdotool).

Используется из scripts/tb_lib.sh после запуска gtkwave: оконный менеджер
не всегда выводит новое окно поверх окон редактора. Скрипт ищет окно по
заголовку и делает XRaiseWindow + XSetInputFocus.
"""
import ctypes
import sys
import time

MATCH = "GTKWave"
MAX_ATTEMPTS = 20          # ~2 c
RETRY_DELAY = 0.1


def find_windows(x, win, found, depth=0):
    if depth > 12:
        return
    root = ctypes.c_ulong()
    parent = ctypes.c_ulong()
    children = ctypes.POINTER(ctypes.c_ulong)()
    nchildren = ctypes.c_uint()
    if not x.XQueryTree(ctypes.c_void_p(x.display), ctypes.c_ulong(win),
                        ctypes.byref(root), ctypes.byref(parent),
                        ctypes.byref(children), ctypes.byref(nchildren)):
        return
    try:
        for i in range(nchildren.value):
            child = children[i]
            name = ctypes.c_char_p()
            if x.XFetchName(ctypes.c_void_p(x.display), ctypes.c_ulong(child),
                            ctypes.byref(name)) and name.value:
                title = name.value.decode("utf-8", "replace")
                x.XFree(name)
                if MATCH in title:
                    found.append(child)
            else:
                if name:
                    x.XFree(name)
            find_windows(x, child, found, depth + 1)
    finally:
        if children:
            x.XFree(children)


def main():
    try:
        xlib = ctypes.CDLL("libX11.so.6")
    except OSError:
        return 1

    xlib.XOpenDisplay.argtypes = [ctypes.c_char_p]
    xlib.XOpenDisplay.restype = ctypes.c_void_p
    xlib.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    xlib.XDefaultRootWindow.restype = ctypes.c_ulong
    xlib.XQueryTree.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong,
        ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_ulong),
        ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),
        ctypes.POINTER(ctypes.c_uint)]
    xlib.XQueryTree.restype = ctypes.c_int
    xlib.XFetchName.argtypes = [ctypes.c_void_p, ctypes.c_ulong,
                                ctypes.POINTER(ctypes.c_char_p)]
    xlib.XFetchName.restype = ctypes.c_int
    xlib.XFree.argtypes = [ctypes.c_void_p]
    xlib.XRaiseWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    xlib.XSetInputFocus.argtypes = [ctypes.c_void_p, ctypes.c_ulong,
                                    ctypes.c_int, ctypes.c_ulong]
    xlib.XFlush.argtypes = [ctypes.c_void_p]
    xlib.XCloseDisplay.argtypes = [ctypes.c_void_p]

    display = xlib.XOpenDisplay(None)
    if not display:
        return 1
    xlib.display = display

    root = xlib.XDefaultRootWindow(ctypes.c_void_p(display))
    for _ in range(MAX_ATTEMPTS):
        found = []
        find_windows(xlib, root, found)
        if found:
            for wid in found:
                xlib.XRaiseWindow(ctypes.c_void_p(display), ctypes.c_ulong(wid))
                xlib.XSetInputFocus(ctypes.c_void_p(display),
                                    ctypes.c_ulong(wid), 2, 0)
            xlib.XFlush(ctypes.c_void_p(display))
            xlib.XCloseDisplay(ctypes.c_void_p(display))
            return 0
        time.sleep(RETRY_DELAY)

    xlib.XCloseDisplay(ctypes.c_void_p(display))
    return 1


if __name__ == "__main__":
    sys.exit(main())
