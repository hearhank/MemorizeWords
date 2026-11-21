import { DictEntry } from '../model/Models';

interface SeedWord {
  word: string;
  ipa: string;
  pos: string;
  meaning: string;
}

export interface SeedUnit {
  title: string;
  words: SeedWord[];
}

function w(word: string, ipa: string, pos: string, meaning: string): SeedWord {
  return { word: word, ipa: ipa, pos: pos, meaning: meaning };
}

export const SEED_UNITS: SeedUnit[] = [
  {
    title: 'Animals',
    words: [
      w('cat', '/kæt/', 'n.', 'a small animal that says meow'),
      w('dog', '/dɒɡ/', 'n.', 'an animal that says woof'),
      w('bird', '/bɜːd/', 'n.', 'an animal with wings that can fly'),
      w('fish', '/fɪʃ/', 'n.', 'an animal that lives in water'),
      w('duck', '/dʌk/', 'n.', 'a bird that swims on water'),
      w('rabbit', '/ˈræbɪt/', 'n.', 'a small animal with long ears'),
      w('monkey', '/ˈmʌŋki/', 'n.', 'an animal that climbs trees'),
      w('tiger', '/ˈtaɪɡə(r)/', 'n.', 'a big wild cat with orange fur'),
      w('elephant', '/ˈelɪfənt/', 'n.', 'a very big animal with a long nose'),
      w('panda', '/ˈpændə/', 'n.', 'a black and white bear from China'),
      w('lion', '/ˈlaɪən/', 'n.', 'a big wild cat with a loud roar'),
      w('horse', '/hɔːs/', 'n.', 'a big animal people can ride')
    ]
  },
  {
    title: 'Food & Drink',
    words: [
      w('apple', '/ˈæpl/', 'n.', 'a round fruit with red or green skin'),
      w('banana', '/bəˈnɑːnə/', 'n.', 'a long yellow fruit'),
      w('orange', '/ˈɒrɪndʒ/', 'n.', 'a round fruit with sweet juice'),
      w('pear', '/peə(r)/', 'n.', 'a sweet fruit that is green or yellow'),
      w('grape', '/ɡreɪp/', 'n.', 'a small round fruit that grows in bunches'),
      w('bread', '/bred/', 'n.', 'a food made from flour and baked'),
      w('rice', '/raɪs/', 'n.', 'small white grains that people cook and eat'),
      w('egg', '/eɡ/', 'n.', 'a round food that comes from a hen'),
      w('cake', '/keɪk/', 'n.', 'a sweet food made for parties'),
      w('milk', '/mɪlk/', 'n.', 'a white drink from cows'),
      w('water', '/ˈwɔːtə(r)/', 'n.', 'a clear liquid that people drink'),
      w('juice', '/dʒuːs/', 'n.', 'a sweet drink made from fruit')
    ]
  },
  {
    title: 'School',
    words: [
      w('book', '/bʊk/', 'n.', 'pages with words that you read'),
      w('pen', '/pen/', 'n.', 'a tool you write with using ink'),
      w('pencil', '/ˈpensl/', 'n.', 'a tool you write with that can be erased'),
      w('ruler', '/ˈruːlə(r)/', 'n.', 'a tool for drawing straight lines'),
      w('eraser', '/ɪˈreɪzə(r)/', 'n.', 'a small thing that removes pencil marks'),
      w('bag', '/bæɡ/', 'n.', 'a thing you carry books in'),
      w('desk', '/desk/', 'n.', 'a table where you read or write'),
      w('chair', '/tʃeə(r)/', 'n.', 'a seat with a back'),
      w('teacher', '/ˈtiːtʃə(r)/', 'n.', 'a person who helps students learn'),
      w('student', '/ˈstjuːdnt/', 'n.', 'a person who learns at school'),
      w('school', '/skuːl/', 'n.', 'a place where children learn'),
      w('classroom', '/ˈklɑːsruːm/', 'n.', 'a room where students have lessons')
    ]
  },
  {
    title: 'Family & Friends',
    words: [
      w('family', '/ˈfæməli/', 'n.', 'a group of people who are related'),
      w('father', '/ˈfɑːðə(r)/', 'n.', 'a male parent'),
      w('mother', '/ˈmʌðə(r)/', 'n.', 'a female parent'),
      w('brother', '/ˈbrʌðə(r)/', 'n.', 'a boy with the same parents as you'),
      w('sister', '/ˈsɪstə(r)/', 'n.', 'a girl with the same parents as you'),
      w('grandpa', '/ˈɡrænpɑː/', 'n.', 'the father of your father or mother'),
      w('grandma', '/ˈɡrænmɑː/', 'n.', 'the mother of your father or mother'),
      w('friend', '/frend/', 'n.', 'a person you like and know well'),
      w('baby', '/ˈbeɪbi/', 'n.', 'a very young child'),
      w('people', '/ˈpiːpl/', 'n.', 'more than one person')
    ]
  },
  {
    title: 'Colours & Numbers',
    words: [
      w('red', '/red/', 'adj.', 'the colour of a tomato'),
      w('blue', '/bluː/', 'adj.', 'the colour of a clear sky'),
      w('green', '/ɡriːn/', 'adj.', 'the colour of grass'),
      w('yellow', '/ˈjeləʊ/', 'adj.', 'the colour of the sun'),
      w('black', '/blæk/', 'adj.', 'the colour of night'),
      w('white', '/waɪt/', 'adj.', 'the colour of snow'),
      w('brown', '/braʊn/', 'adj.', 'the colour of chocolate'),
      w('pink', '/pɪŋk/', 'adj.', 'a light red colour'),
      w('one', '/wʌn/', 'num.', 'the number 1'),
      w('two', '/tuː/', 'num.', 'the number 2'),
      w('three', '/θriː/', 'num.', 'the number 3'),
      w('four', '/fɔː(r)/', 'num.', 'the number 4'),
      w('five', '/faɪv/', 'num.', 'the number 5'),
      w('ten', '/ten/', 'num.', 'the number 10')
    ]
  },
  {
    title: 'Body',
    words: [
      w('head', '/hed/', 'n.', 'the top part of your body'),
      w('eye', '/aɪ/', 'n.', 'the part of your body you see with'),
      w('ear', '/ɪə(r)/', 'n.', 'the part of your body you hear with'),
      w('nose', '/nəʊz/', 'n.', 'the part of your face you smell with'),
      w('mouth', '/maʊθ/', 'n.', 'the part of your face you eat with'),
      w('hand', '/hænd/', 'n.', 'the part at the end of your arm'),
      w('foot', '/fʊt/', 'n.', 'the part at the end of your leg'),
      w('arm', '/ɑːm/', 'n.', 'the long part between your shoulder and hand'),
      w('leg', '/leɡ/', 'n.', 'the long part you stand on')
    ]
  },
  {
    title: 'Actions',
    words: [
      w('run', '/rʌn/', 'v.', 'to move quickly on your feet'),
      w('jump', '/dʒʌmp/', 'v.', 'to push yourself up into the air'),
      w('swim', '/swɪm/', 'v.', 'to move through water'),
      w('sing', '/sɪŋ/', 'v.', 'to make music with your voice'),
      w('dance', '/dɑːns/', 'v.', 'to move your body to music'),
      w('read', '/riːd/', 'v.', 'to look at words and understand them'),
      w('write', '/raɪt/', 'v.', 'to make words with a pen or pencil'),
      w('draw', '/drɔː/', 'v.', 'to make a picture with a pen or pencil'),
      w('play', '/pleɪ/', 'v.', 'to do something for fun'),
      w('eat', '/iːt/', 'v.', 'to put food in your mouth'),
      w('drink', '/drɪŋk/', 'v.', 'to take liquid into your mouth'),
      w('sleep', '/sliːp/', 'v.', 'to rest with your eyes closed')
    ]
  },
  {
    title: 'Feelings & Size',
    words: [
      w('happy', '/ˈhæpi/', 'adj.', 'feeling good and smiling'),
      w('sad', '/sæd/', 'adj.', 'feeling unhappy'),
      w('big', '/bɪɡ/', 'adj.', 'large in size'),
      w('small', '/smɔːl/', 'adj.', 'little in size'),
      w('tall', '/tɔːl/', 'adj.', 'having a long body or height'),
      w('short', '/ʃɔːt/', 'adj.', 'not tall, or not long'),
      w('hot', '/hɒt/', 'adj.', 'having a high temperature'),
      w('cold', '/kəʊld/', 'adj.', 'having a low temperature'),
      w('good', '/ɡʊd/', 'adj.', 'nice or right'),
      w('bad', '/bæd/', 'adj.', 'not good')
    ]
  },
  {
    title: 'Time & Greetings',
    words: [
      w('morning', '/ˈmɔːnɪŋ/', 'n.', 'the early part of the day'),
      w('afternoon', '/ˌɑːftəˈnuːn/', 'n.', 'the time after noon'),
      w('evening', '/ˈiːvnɪŋ/', 'n.', 'the time before night'),
      w('night', '/naɪt/', 'n.', 'the dark part of the day'),
      w('hello', '/həˈləʊ/', 'int.', 'a word you say when you meet someone'),
      w('goodbye', '/ˌɡʊdˈbaɪ/', 'int.', 'a word you say when you leave'),
      w('please', '/pliːz/', 'adv.', 'a polite word when you ask for something'),
      w('sorry', '/ˈsɒri/', 'adj.', 'a word you say when you make a mistake'),
      w('thank you', '/ˈθæŋk juː/', 'phr.', 'words you say to show you are grateful'),
      w('welcome', '/ˈwelkəm/', 'int.', 'a word you say to greet someone')
    ]
  },
  {
    title: 'Home & Transport',
    words: [
      w('house', '/haʊs/', 'n.', 'a building where people live'),
      w('home', '/həʊm/', 'n.', 'the place where you live'),
      w('room', '/ruːm/', 'n.', 'a space inside a building'),
      w('door', '/dɔː(r)/', 'n.', 'the part you open to go into a room'),
      w('window', '/ˈwɪndəʊ/', 'n.', 'glass in a wall that lets in light'),
      w('bed', '/bed/', 'n.', 'a piece of furniture you sleep on'),
      w('bus', '/bʌs/', 'n.', 'a long vehicle for many people'),
      w('car', '/kɑː(r)/', 'n.', 'a vehicle with four wheels'),
      w('bike', '/baɪk/', 'n.', 'a vehicle with two wheels that you ride'),
      w('train', '/treɪn/', 'n.', 'a long vehicle that runs on tracks'),
      w('plane', '/pleɪn/', 'n.', 'a vehicle that flies in the sky'),
      w('ship', '/ʃɪp/', 'n.', 'a large boat that sails on the sea')
    ]
  },
  {
    title: 'Nature',
    words: [
      w('sun', '/sʌn/', 'n.', 'the bright star in the sky during the day'),
      w('moon', '/muːn/', 'n.', 'the bright object in the night sky'),
      w('star', '/stɑː(r)/', 'n.', 'a small bright light in the night sky'),
      w('rain', '/reɪn/', 'n.', 'water that falls from clouds'),
      w('snow', '/snəʊ/', 'n.', 'soft white ice that falls from clouds'),
      w('wind', '/wɪnd/', 'n.', 'air that moves'),
      w('tree', '/triː/', 'n.', 'a tall plant with a trunk and branches'),
      w('flower', '/ˈflaʊə(r)/', 'n.', 'the colourful part of a plant'),
      w('river', '/ˈrɪvə(r)/', 'n.', 'a long line of water that flows'),
      w('mountain', '/ˈmaʊntən/', 'n.', 'a very high hill')
    ]
  }
];

export function seedDictionary(): DictEntry[] {
  const entries: DictEntry[] = [];
  for (const unit of SEED_UNITS) {
    for (const item of unit.words) {
      entries.push({
        word: item.word,
        ipa: item.ipa,
        ipaUs: '',
        pos: item.pos,
        meaning: item.meaning,
        meaningCn: '',
        example: '',
        builtin: true
      });
    }
  }
  return entries;
}
