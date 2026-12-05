import {
  getUserProfile,
  loginUser,
  logoutUser,
  refreshAccessToken,
  registerUser,
} from '../services/authService.js';

export async function register(req, res, next) {
  try {
    const result = await registerUser(req.body || {});
    res.status(201).json(result);
  } catch (err) {
    next(err);
  }
}

export async function login(req, res, next) {
  try {
    const result = await loginUser(req.body || {});
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function refresh(req, res, next) {
  try {
    const result = await refreshAccessToken(req.body?.refreshToken);
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function logout(req, res, next) {
  try {
    await logoutUser(req.body?.refreshToken);
    res.json({ ok: true });
  } catch (err) {
    next(err);
  }
}

export async function profile(req, res, next) {
  try {
    const data = await getUserProfile(req.user.id);
    res.json(data);
  } catch (err) {
    next(err);
  }
}
