// 单词配图：resources/rawfile/wordart/<word>.png，256x256 透明底简笔画
// 只能用字面量 Resource，$rawfile 不支持运行时拼接路径
const WORD_ART: Record<string, Resource> = {
  'ant': $rawfile('wordart/ant.png'),
  'bear': $rawfile('wordart/bear.png'),
  'bee': $rawfile('wordart/bee.png'),
  'bird': $rawfile('wordart/bird.png'),
  'camel': $rawfile('wordart/camel.png'),
  'cat': $rawfile('wordart/cat.png'),
  'chicken': $rawfile('wordart/chicken.png'),
  'cow': $rawfile('wordart/cow.png'),
  'crab': $rawfile('wordart/crab.png'),
  'crow': $rawfile('wordart/crow.png'),
  'deer': $rawfile('wordart/deer.png'),
  'dinosaur': $rawfile('wordart/dinosaur.png'),
  'dog': $rawfile('wordart/dog.png'),
  'dolphin': $rawfile('wordart/dolphin.png'),
  'duck': $rawfile('wordart/duck.png'),
  'eagle': $rawfile('wordart/eagle.png'),
  'elephant': $rawfile('wordart/elephant.png'),
  'fox': $rawfile('wordart/fox.png'),
  'frog': $rawfile('wordart/frog.png'),
  'giraffe': $rawfile('wordart/giraffe.png'),
  'goat': $rawfile('wordart/goat.png'),
  'goose': $rawfile('wordart/goose.png'),
  'horse': $rawfile('wordart/horse.png'),
  'kangaroo': $rawfile('wordart/kangaroo.png'),
  'koala': $rawfile('wordart/koala.png'),
  'lion': $rawfile('wordart/lion.png'),
  'monkey': $rawfile('wordart/monkey.png'),
  'mosquito': $rawfile('wordart/mosquito.png'),
  'mouse': $rawfile('wordart/mouse.png'),
  'owl': $rawfile('wordart/owl.png'),
  'panda': $rawfile('wordart/panda.png'),
  'parrot': $rawfile('wordart/parrot.png'),
  'penguin': $rawfile('wordart/penguin.png'),
  'pig': $rawfile('wordart/pig.png'),
  'pigeon': $rawfile('wordart/pigeon.png'),
  'rabbit': $rawfile('wordart/rabbit.png'),
  'shark': $rawfile('wordart/shark.png'),
  'sheep': $rawfile('wordart/sheep.png'),
  'snake': $rawfile('wordart/snake.png'),
  'sparrow': $rawfile('wordart/sparrow.png'),
  'spider': $rawfile('wordart/spider.png'),
  'swan': $rawfile('wordart/swan.png'),
  'tiger': $rawfile('wordart/tiger.png'),
  'turkey': $rawfile('wordart/turkey.png'),
  'turtle': $rawfile('wordart/turtle.png'),
  'whale': $rawfile('wordart/whale.png'),
  'wolf': $rawfile('wordart/wolf.png'),
  'worm': $rawfile('wordart/worm.png'),
  'zebra': $rawfile('wordart/zebra.png')
};

// 没有配图的单词返回 undefined，卡片不显示图片区块
export function wordArtOf(word: string): Resource | undefined {
  const key = word.trim().toLowerCase();
  return WORD_ART[key];
}
