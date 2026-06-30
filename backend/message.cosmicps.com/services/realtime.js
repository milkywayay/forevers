let io = null;

function setIO(nextIO) {
  io = nextIO;
}

function getIO() {
  return io;
}

function emitToUser(userId, event, payload) {
  if (!io) return false;
  if (!userId) return false;
  io.to(`user_${userId}`).emit(event, payload);
  return true;
}

module.exports = {
  setIO,
  getIO,
  emitToUser
};

