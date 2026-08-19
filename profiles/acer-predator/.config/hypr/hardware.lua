-- Acer Predator Helios 300 PH315-52
--
-- Keep Hyprland's renderer selection automatic so the Intel UHD 630 remains
-- the low-power default and NVIDIA outputs can still be discovered. NVIDIA
-- applications are launched through prime-run; no global NVIDIA GL vendor or
-- DRM device override belongs in the compositor profile.

-- Coffee Lake UHD 630 uses Intel's modern iHD VA-API driver.
hl.env("LIBVA_DRIVER_NAME", "iHD")
