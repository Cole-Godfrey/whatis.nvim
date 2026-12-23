// the only two functions the lua runtime uses from lodash
export default {
  isArray: Array.isArray,
  isPlainObject: (x) => x !== null && typeof x === 'object' && Object.getPrototypeOf(x) === Object.prototype,
}
