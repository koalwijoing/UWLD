"""估算网格截断对 100 m 长期光斑的影响：相位屏只含 |kx|,|ky| <= pi/dx 的方形频带（288、576 网格，0.2 m 窗口）。
用截断后的结构函数求 rho0（D=2），再按 W_LT = hypot(W, 2L/(k_m rho0)) 估算 50 mm 半径孔径的长期收集比，
与 layer_check.m 的数值结果比较。谱与 criteria_100m.py 相同（Nikishov，深海假设参数）。"""
import numpy as np
from scipy.optimize import brentq

lam, nw, W0, L = 450e-9, 1.333, 0.05, 100.0
eps, nu, omega = 1e-6, 1e-6, -3.0
k0, km = 2 * np.pi / lam, 2 * np.pi * nw / lam
window = 0.2
sim = {(4e-6, 288): 0.8595, (4e-6, 576): 0.8078, (1e-6, 288): 0.8529, (1e-6, 576): 0.8108,
       (1e-7, 288): 0.8636, (1e-7, 576): 0.8582}


def psd(kk, chi):
    eta = (nu ** 3 / eps) ** 0.25
    e = kk * eta
    d = 8.284 * e ** (4 / 3) + 12.978 * e ** 2
    mix = np.exp(-0.01863 * d) + np.exp(-0.00019 * d) / omega ** 2 - 2 * np.exp(-0.00941 * d) / omega
    with np.errstate(divide="ignore", invalid="ignore"):
        out = 0.388e-8 * eps ** (-1 / 3) * chi * kk ** (-11 / 3) * (1 + 2.35 * e ** (2 / 3)) * mix
    return np.where(kk > 0, out, 0.0)


def d_square(r, chi, kmax, m=3001):
    # D(r) = 2 * 2*pi*k0^2*L * double integral over the square band of Phi_n(k) (1 - cos(kx r)), x direction
    # integrate over one quadrant on a log-spaced grid (x4 by symmetry)
    g = np.concatenate([[0.0], np.logspace(-1, np.log10(kmax), m)])
    KX, KY = np.meshgrid(g, g, indexing="ij")
    f = psd(np.hypot(KX, KY), chi) * (1 - np.cos(KX * r))
    inner = np.trapezoid(f, g, axis=1)
    return 4 * np.pi * k0 ** 2 * L * 4 * np.trapezoid(inner, g)


def d_full(r, chi):
    from scipy.special import j0
    k = np.logspace(-10, 6, 32769)
    return 8 * np.pi ** 2 * k0 ** 2 * L * np.trapezoid(k * psd(k, chi) * (1 - j0(k * r)), k)


def capture(rho0):
    wlt = np.hypot(W0, 2 * L / (km * rho0))
    return wlt, 1 - np.exp(-2 * (0.05 / wlt) ** 2)


for chi in [4e-6, 1e-6, 1e-7]:
    rho_full = brentq(lambda r: d_full(r, chi) - 2, 1e-7, 1.0)
    w_full, c_full = capture(rho_full)
    print(f"chiT={chi:.0e}: full spectrum rho0 {rho_full*1e3:.3g} mm, W_LT {w_full*1e3:.3g} mm, capture r<=50 mm {c_full:.3f}")
    for grid in [288, 576]:
        dx = window / grid
        kmax = np.pi / dx
        f = lambda r: d_square(r, chi, kmax) - 2
        rho = brentq(f, 1e-6, 1.0) if f(1.0) > 0 else np.inf
        w, c = capture(rho)
        print(f"    grid {grid}: band |kx|,|ky| <= {kmax:.0f} rad/m; truncated rho0 {rho*1e3:.3g} mm, W_LT {w*1e3:.3g} mm, "
              f"estimated capture {c:.3f}; simulated {sim[(chi, grid)]:.3f}")
